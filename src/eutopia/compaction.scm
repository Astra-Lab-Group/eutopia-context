;;; eutopia-compaction — replace a range of the surface with one summary.
;;;
;;; Written from docs/reference/compaction.md and docs/reference/backends.md.
;;;
;;; The caller chooses the range; the trigger is recorded and not acted on; a
;;; failed compaction leaves the surface unchanged. What the component
;;; guarantees is that the reason is written down and that the record keeps
;;; every message it replaced.

(define-module (eutopia compaction)
  #:use-module (eutopia service)
  #:use-module (eutopia cordis)
  #:use-module (srfi srfi-1)
  #:use-module (ice-9 format)
  #:use-module (eutopia session)
  #:export (
            component-provides component-version
            compaction-effect-body compaction-service
            compact! replay compaction-summary-marker
            compaction-result? compaction-failed? compaction-result-summary
            compaction-result-shadowed compaction-result-trigger
            compact-entry?
            default-backend basic-backend lcm-backend
            backend-declaration declaration-lossless declaration-auditable
            declaration-model-dependent
            context-blocks? summary-marker
            failing-backend growing-backend))

(define (karg args key default)
  (let loop ((r args))
    (cond ((null? r) default)
          ((null? (cdr r)) default)
          ((eq? (car r) key) (cadr r))
          (else (loop (cddr r))))))

;; ---------------------------------------------------------------------------
;; The marker
;; ---------------------------------------------------------------------------

;; A summary carries a marker, and the marker is the same for every backend. A
;; consumer that had to know which backend wrote a summary could not recognize
;; condensed history after a clone.
(define compaction-summary-marker "<compacted-history>")

(define (summary-marker summary)
  (let ((p (assq 'marker summary)))
    (and p (cdr p))))

(define (make-summary text)
  "A summary is context blocks, not a bare string: it replaces messages, so it
   is a message."
  (list (cons 'marker compaction-summary-marker)
        (cons 'blocks (list (cons 'kind 'text) (cons 'text text)))))

(define (context-blocks? summary)
  (let ((p (assq 'blocks summary)))
    (and p (pair? (cdr p)))))

(define (summary-text summary)
  (let* ((blocks (let ((p (assq 'blocks summary))) (and p (cdr p)))))
    (if (list? blocks)
        (let ((text (assq 'text blocks)))
          (or (and text (cdr text)) ""))
        (format #f "~a" blocks))))

;; ---------------------------------------------------------------------------
;; A backend and its declarations
;; ---------------------------------------------------------------------------

;; A backend declares what its output is like; a deployment chooses by it. These
;; are properties of the output, not of the mechanism.
(define (make-declaration lossless auditable model-dependent)
  (list (cons 'lossless lossless)
        (cons 'auditable auditable)
        (cons 'model-dependent model-dependent)))

(define (declare name summarize declaration)
  (list (cons 'name name)
        (cons 'summarize summarize)
        (cons 'declaration declaration)))

(define (backend-declaration backend)
  (let ((p (assq 'declaration (cdr backend))))
    (and p (cdr p))))

(define (declaration-lossless d) (cdr (assq 'lossless d)))
(define (declaration-auditable d) (cdr (assq 'auditable d)))
(define (declaration-model-dependent d) (cdr (assq 'model-dependent d)))

(define (backend-summarize backend)
  (let ((p (assq 'summarize (cdr backend))))
    (and p (cdr p))))

;; `basic`: a model writes a summary. It frees large context and loses detail.
(define (basic-backend)
  (declare 'basic
           (lambda (messages target)
             (make-summary
              (format #f "Key concepts: … Files and code: … Pending jobs: … (~a messages, target ~a)"
                      (length messages) target)))
           (make-declaration #f #t #t)))

;; `lcm`: a deterministic digest, one node per unit. It loses nothing and frees
;; less; no model call is needed.
(define (lcm-backend)
  (declare 'lcm
           (lambda (messages target)
             (make-summary
              (format #f "~a"
                      (map (lambda (m)
                             (format #f "[~a] ~a (~a tokens)"
                                     (or (cdr (assq 'position m)) "?")
                                     (or (cdr (assq 'kind m)) "unit")
                                     (or (cdr (assq 'tokens m)) 0)))
                           messages))))
           (make-declaration #t #t #f)))

(define (default-backend)
  (basic-backend))

;; A backend that fails: no summary at all.
(define (failing-backend)
  (declare 'failing
           (lambda (messages target) #f)
           (make-declaration #f #t #t)))

;; A backend whose summary is larger than what it replaces.
(define (growing-backend)
  (declare 'growing
           (lambda (messages target)
             (make-summary (make-string (* 4000 (max 1 (length messages))) #\y)))
           (make-declaration #f #t #t)))

;; ---------------------------------------------------------------------------
;; The call
;; ---------------------------------------------------------------------------

;; The session is the core's: `compaction.md` states that the surface this component acts
;; on is Session's, and `session.md` defines a record as appended entries with an
;; identifier, a time, a kind and a content. Nothing here reads or writes a second shape.

(define (positions-in range)
  "The surface positions a range names, inclusive."
  (let ((start (car range)) (end (cdr range)))
    (iota (+ 1 (- end start)) start)))

;; A record entry's content is a value: a task is text, a reply carries text and its tool
;; calls, a tool result carries its id, name and text. Measuring only a bare string would
;; read every structured entry as empty, and a summary would then always look larger than the
;; range it replaces — compaction would fail on every real transcript.
(define (content-chars content)
  "How many characters CONTENT would put on the surface."
  (cond
   ((not content) 0)
   ((string? content) (string-length content))
   ((and (list? content) (every pair? content))
    (fold + 0 (map (lambda (pair)
                     (content-chars (if (pair? (cdr pair)) (cadr pair) (cdr pair))))
                   content)))
   ((list? content) (fold + 0 (map content-chars content)))
   ((symbol? content) (string-length (symbol->string content)))
   ((number? content) (string-length (number->string content)))
   (else 0)))

(define (entry-chars entry)
  (content-chars (entry-content-of entry)))

(define (make-result status . args)
  (list 'compaction-result
        (cons 'status status)
        (cons 'summary (karg args #:summary #f))
        (cons 'shadowed (karg args #:shadowed '()))
        (cons 'trigger (karg args #:trigger #f))
        (cons 'tokens-freed (karg args #:tokens-freed 0))
        (cons 'reason (karg args #:reason #f))))

(define (rfield r key)
  (let ((p (assq key (cdr r))))
    (and p (cdr p))))

(define (compaction-result? x)
  (and (pair? x) (eq? (car x) 'compaction-result)))
(define (compaction-failed? x)
  (and (compaction-result? x) (eq? (rfield x 'status) 'failed)))
(define (compaction-result-summary x) (rfield x 'summary))
(define (compaction-result-shadowed x) (rfield x 'shadowed))
(define (compaction-result-trigger x) (rfield x 'trigger))

(define (compact! session range . args)
  "Replace RANGE of the surface with one summary.

   The range is chosen by the caller: a compaction that selected its own range
   would be a policy in a mechanism. The trigger is recorded and not acted on.
   A failed compaction leaves the surface unchanged — no compact entry, and the
   surface keeps its range.

   A surface position is a 1-based index into the surface, which is the order
   the entries were appended. The record keeps every entry; the compact entry
   says which positions it shadows, and the surface projection reads that."
  (let* ((trigger (karg args #:trigger 'manual))
         (target (karg args #:target 2000))
         (backend (or (karg args #:backend #f) (default-backend)))
         (positions (positions-in range))
         (entries (session-entries session))
         (indexed (map cons (iota (length entries) 1) entries))
         (covered (filter (lambda (pair) (memv (car pair) positions)) indexed))
         (chars-before (fold + 0 (map (lambda (p) (entry-chars (cdr p))) covered)))
         (summarize (backend-summarize backend))
         ;; The backend is given the units it is summarizing, each with the
         ;; position it holds, so a digest can name a back-reference.
         (units (map (lambda (p)
                       (list (cons 'position (car p))
                             (cons 'kind (entry-kind-of (cdr p)))
                             (cons 'tokens (round (/ (entry-chars (cdr p)) 4)))))
                     covered))
         (outcome (catch #t (lambda () (summarize units target))
                         (lambda (key . rest) #f)))
         (summary (and (pair? outcome) outcome))
         (chars-after (if summary (string-length (summary-text summary)) 0)))
    (cond
     ((not summary)
      (make-result 'failed #:trigger trigger #:reason 'backend-failed))
     ((> chars-after chars-before)
      (make-result 'failed #:trigger trigger #:reason 'summary-larger-than-range))
     (else
      ;; session.md §Record entries: "A `compact` entry, plus the summary as an entry."
      ;; The summary is a message the model is shown, so it is written as its own entry
      ;; and takes the range's positions; the compact entry is the bookkeeping that says
      ;; which positions those were.
      (session-append
       session
       (session-entry (kind 'summary)
                      (content summary)
                      (producer 'model)))
      (session-append
       session
       (session-entry (kind 'compact)
                      (content (list (cons 'shadowed range)
                                     (cons 'trigger trigger)))
                      (producer 'system)))
      (make-result 'ok
                   #:summary summary
                   #:shadowed range
                   #:trigger trigger
                   #:tokens-freed (- (round (/ chars-before 4))
                                     (round (/ chars-after 4))))))))

;; ---------------------------------------------------------------------------
;; Replay
;; ---------------------------------------------------------------------------

(define (compact-entry? entry)
  (and (entry? entry) (eq? (entry-kind-of entry) 'compact)))

(define (make-session)
  (session-open))

(define (replay entries)
  "Apply the record again, so what the model saw can be produced from the record
   alone. The record holds the summary and the range; applying the rule again
   yields the same surface.

   A summary is an ordinary entry and is carried over as one. The compact entry
   is rebuilt from the range it names, because that range is what the projection
   reads to know what not to show."
  (let ((session (make-session)))
    ;; Oldest first, so a later compaction sees what an earlier one left.
    (for-each
     (lambda (entry)
       (if (compact-entry? entry)
           (let* ((fields (entry-content-of entry))
                  (range (assq-ref fields 'shadowed)))
             (session-append
              session
              (session-entry (kind 'compact)
                             (content (list (cons 'shadowed range)
                                            (cons 'trigger (assq-ref fields 'trigger))))
                             (producer 'system))))
           (session-append session entry)))
     entries)
    session))

;; ---------------------------------------------------------------------------
;; The component
;; ---------------------------------------------------------------------------

(define (component-provides) '(eutopia-compaction))
(define (component-version) "0.1.0")

(define (compaction-service)
  "What a consumer of this component may call."
  (list 'service
        (cons 'compact! compact!)
        (cons 'replay replay)
        (cons 'result-summary compaction-result-summary)
        (cons 'result-shadowed compaction-result-shadowed)
        (cons 'result-trigger compaction-result-trigger)))

(define (compaction-effect-body ctx config)
  "The component's effect body. The kernel calls it as `(body instance-ctx config)`."
  (ctx-provide ctx 'eutopia-compaction (compaction-service)))


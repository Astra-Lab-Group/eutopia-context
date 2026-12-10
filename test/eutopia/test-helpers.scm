;;; eutopia-context — fixtures for the contract suite.
;;;
;;; Test scaffolding, not part of any component's contract. A component that
;;; exported `make-test-session` would be shipping test code as API: the next
;;; caller would find it, depend on it, and the module would grow a second
;;; reason to change.
;;;
;;; The session is the core's — `eutopia-context` builds against `eutopia`, and
;;; `compaction.md` states that the surface it acts on is Session's. The entries
;;; are records with an identifier, a time, a kind and a content, exactly as
;;; `session.md` describes them; nothing here invents a second shape for them.
;;;
;;; The session here is deliberately used to measure a *surface*, which is the
;;; part of the record a model is shown, not the whole record. Entries are what
;;; the caller appended; the surface is their content.

(define-module (eutopia test-helpers)
  #:use-module (srfi srfi-1)
  #:use-module (ice-9 format)
  #:use-module (eutopia session)
  #:export (make-test-session
            session-append! session-surface
            surface-character-count
            test-reply range-of)
  ;; The core's own reader, re-exported rather than wrapped: a wrapper that called it by
  ;; this name would be calling itself.
  #:re-export (session-entries))

;; ---------------------------------------------------------------------------
;; A session
;; ---------------------------------------------------------------------------

(define (make-test-session)
  "A session with nothing in it."
  (session-open (id "test") (producer 'user)))

(define (session-append! s entry)
  (session-append s entry)
  entry)

(define (test-reply i)
  "Entry i, with enough text to make a surface size worth measuring."
  (session-entry (kind 'reply)
                 (content (make-string (min (+ 200 (* i 17)) 4000) #\x))
                 (producer 'model)))

;; ---------------------------------------------------------------------------
;; The surface
;; ---------------------------------------------------------------------------

(define (entry-field entry key)
  "ENTRY's value for KEY when the entry carries it as content, which is where a
   `compact` entry keeps the range it replaced and the summary that took its place."
  (let ((c (entry-content-of entry)))
    (and (pair? c) (assq-ref c key))))

(define (session-surface s)
  "What the model is shown: the surface after every compaction in the record.

   A compact entry shadows a range of surface positions and replaces it with one
   summary. The record keeps the originals; this projection does not show them.
   An element is a content value, so a summary appears where the range was."
  (let ((entries (session-entries s))
        (shadowed '())
        (shown '()))
    ;; Oldest first: a later compaction's range refers to the surface as it was
    ;; when that call was made.
    (for-each
     (lambda (entry)
       (if (eq? (entry-kind-of entry) 'compact)
           ;; Bookkeeping only: the summary was written as its own entry just before
           ;; this one, and it is that entry which appears where the range was.
           (let ((range (entry-field entry 'shadowed)))
             (set! shadowed
                   (append (iota (+ 1 (- (cdr range) (car range))) (car range))
                           shadowed)))
           (set! shown (cons (entry-content-of entry) shown))))
     entries)
    ;; Positions are 1-based over the entries; a shadowed position is not shown.
    (let ((all (reverse shown))
          (positions (iota (length shown) 1)))
      (map cdr (filter (lambda (pair) (not (memv (car pair) shadowed)))
                       (map cons positions all))))))

(define (surface-character-count s)
  "How many characters the surface holds. The meter estimates a token count from
   this, so it is here to be compared against the estimate, not to be the answer."
  (fold (lambda (element total)
          (+ total (if (string? element) (string-length element) 0)))
        0 (session-surface s)))

;; ---------------------------------------------------------------------------
;; Ranges
;; ---------------------------------------------------------------------------

(define (range-of start end)
  "The surface positions START..END, inclusive, as the contract writes them."
  (cons start end))

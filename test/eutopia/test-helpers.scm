;;; eutopia-context — fixtures for the contract suite.
;;;
;;; Test scaffolding, not part of any component's contract. A component that
;;; exported `make-test-session` would be shipping test code as API: the next
;;; caller would find it, depend on it, and the module would grow a second
;;; reason to change.
;;;
;;; The session here is deliberately a different shape from the tool-surface
;;; session: a context reading measures a *surface*, which is the part of the
;;; record a model is shown, not the whole record. Entries are what the caller
;;; appended; the surface is their content.

(define-module (eutopia test-helpers)
  #:use-module (srfi srfi-1)
  #:use-module (ice-9 format)
  #:export (make-test-session
            session-append! session-entries session-surface
            surface-character-count
            test-reply range-of))

;; ---------------------------------------------------------------------------
;; A session
;; ---------------------------------------------------------------------------

(define (make-test-session)
  "A session with nothing in it. Entries are a list of alists, newest first."
  (vector 'test-session '()))

(define (session-entries s)
  (reverse (vector-ref s 1)))

(define (session-append! s entry)
  (vector-set! s 1 (cons entry (vector-ref s 1)))
  entry)

(define (test-reply i)
  "Entry i, with enough text to make a surface size worth measuring."
  (list (cons 'id (format #f "e~a" i))
        (cons 'kind 'reply)
        (cons 'content (make-string (min (+ 200 (* i 17)) 4000) #\x))))

;; ---------------------------------------------------------------------------
;; The surface
;; ---------------------------------------------------------------------------

(define (field entry key)
  (let ((p (assq key entry)))
    (and p (cdr p))))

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
       (if (eq? (field entry 'kind) 'compact)
           (let* ((range (field entry 'shadowed))
                  (summary (field entry 'summary)))
             (set! shadowed
                   (append (iota (+ 1 (- (cdr range) (car range))) (car range))
                           shadowed))
             (set! shown (cons summary shown)))
           (set! shown (cons (field entry 'content) shown))))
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

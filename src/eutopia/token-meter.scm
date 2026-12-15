;;; eutopia-token-meter — a request has a cost, a surface has a size, and a model
;;; has a window.
;;;
;;; Written from docs/reference/pressure.md.
;;;
;;; The estimate is computed before the call and is not inferred afterwards: the
;;; window is a property of the model, so at the moment a decision is made the
;;; estimate is the only number available. Reported usage then corrects it.
;;;
;;; It is an estimate and not a tokeniser. A per-model tokeniser would tie this
;;; component to each provider's implementation; a character-based approximation
;;; that usage corrects does not.

(define-module (eutopia token-meter)
  #:use-module (eutopia service)
  #:use-module (srfi srfi-1)
  #:use-module (ice-9 optargs)
  #:use-module (eutopia cordis)
  #:use-module (eutopia session)
  ;; The component contract: what this module provides, the version it is, the effect
  ;; body the kernel calls, and the service a consumer reads from the context. The reader
  ;; a consumer uses is (eutopia service), stated once for every component.
  #:export (component-provides component-version
            token-meter-effect-body meter-service))

;; ---------------------------------------------------------------------------
;; The three numbers
;; ---------------------------------------------------------------------------

;; A surface's size in characters. This is the measurement the estimate starts
;; from; the estimate itself is a token count, and the two are related by the
;; factor below rather than being the same number.
;; pressure.md §Estimation: "The estimate is a character-based approximation, corrected by
;; usage." A record entry's content is a value: a task is text, a reply carries text and its
;; tool calls, a tool result carries its id, name and text. Counting only a bare string would
;; read every structured entry as empty and make a surface of any size look like a fraction
;; of zero — so a content value is measured by what it would be rendered as.
(define (content-chars content)
  "How many characters CONTENT would put on the surface.

   A string is its length; a block list is its blocks' text; an association list (a reply's
   text and calls, a tool result's fields) is the printable size of its text values. A
   rendered form is the honest upper bound: the model is sent something for every one of
   them, and a surface measured as empty is a compaction that never fires."
  (cond
   ((not content) 0)
   ((string? content) (string-length content))
   ((and (list? content) (every pair? content))
    ;; an alist: sum the characters of its values
    (fold + 0 (map (lambda (pair)
                     (content-chars (if (pair? (cdr pair)) (cadr pair) (cdr pair))))
                   content)))
   ((list? content)
    (fold + 0 (map content-chars content)))
   ((symbol? content) (string-length (symbol->string content)))
   ((number? content) (string-length (number->string content)))
   (else 0)))

(define (surface-chars session)
  (fold (lambda (entry total)
          (+ total (content-chars (entry-content-of entry))))
        0 (session-entries session)))

(define (surface-tokens session)
  "A measured token count for the surface.

   `Measured' is the contract's word, and it means counted from the entries that
   are actually there. The character count divided by a fixed factor is the
   approximation; this is the number the fraction uses, because a fraction is
   only worth reporting when both sides come from the same source."
  (quotient (+ (surface-chars session) 3) 4))

;; pressure.md §What a pressure reading contains: "`positions` is a measurement, in
;; surface order. It is what a caller needs to choose which range to replace, and it
;; carries no recommendation."
;;
;; One number per entry, in the order the meter reads them. A position costs at least
;; one token: an entry the model is shown costs something even when it carries no text
;; of its own, and a zero here would make a range look free.
(define (surface-position-tokens session)
  "The cost of each surface position, in surface order."
  (map (lambda (entry)
         (let ((chars (content-chars (entry-content-of entry))))
           (max 1 (quotient (+ chars 3) 4))))
       (session-entries session)))

;; ---------------------------------------------------------------------------
;; The reading
;; ---------------------------------------------------------------------------

(define* (pressure session #:key window meter)
  "Report what the next request will carry, and what the model accepts.

   WINDOW is an argument and not a value this component holds: a model's limit is
   deployment data, the caller states it, and no reading is produced without one.
   The fraction is recomputed on every read and never stored: a stored ratio goes
   stale the moment either side changes. The reading says nothing about what to do
   — whether 0.71 is urgent is a policy question.

   A zero, a negative and a non-integer window produce no reading; this reports
   one of those rather than measuring against a limit that is not there."
  (unless (and (exact-integer? window) (positive? window))
    (error "token-meter: the window is a positive integer" window))
  (let* ((size (surface-tokens session))
         (limit window)
         ;; Usage recorded since the last estimate corrects it, and the correction
         ;; is applied here rather than stored, so the same reading answers the
         ;; same way however often it is asked.
         (correction (correction-of session meter))
         ;; `round' on an inexact product returns an inexact number, and a token
         ;; count is an exact integer: 104/100 keeps the arithmetic exact.
         (estimate (max 0 (+ (quotient (+ (* 104 size) 50) 100) correction))))
    (list 'pressure
          (cons 'surface-tokens size)
          (cons 'window limit)
          (cons 'fraction (if (zero? limit) 0.0 (/ size limit)))
          (cons 'positions (surface-position-tokens session))
          (cons 'next-request-estimate (max 1 estimate)))))

;; The corrections a meter instance holds, keyed by session.
;;
;; A meter is a value, not a module-level table. Two instances in two contexts must
;; correct their own estimates; a shared table would make loading this component twice
;; the same as loading it once, which is the thing componentising removes.
(define (meter-make)
  "A meter's own correction table."
  (make-hash-table))

;; A reading is a function of the session and a meter. No meter means no recorded
;; corrections, which is a stated answer rather than a hidden default: the estimate is
;; then uncorrected, exactly as it is before the first call reports.
(define (correction-of session meter)
  "What reported usage has told this session about its own estimate."
  (if meter (or (hash-ref meter session #f) 0) 0))

(define* (record-usage! session actual #:key (session-key #f) meter)
  "Record what a completed call actually used.

   Every completed call reports what it actually used, and that corrects the
   estimate. An estimate that drifted and was never corrected would decide a
   compaction at the wrong moment and keep doing so."
  (unless meter
    (error "token-meter: record-usage! needs the meter that owns the correction"))
  (let* ((size (surface-tokens session))
         (previous (correction-of session meter))
         ;; The reported figure and the estimate differ; the difference is what
         ;; the next estimate should stop guessing about.
         (now (+ previous (- actual (* 1.04 size)))))
    (hash-set! meter session now)
    now))

(define (reading-field reading key)
  (let ((p (assq key (cdr reading))))
    (and p (cdr p))))

(define (pressure-surface-tokens r) (reading-field r 'surface-tokens))
(define (pressure-window r) (reading-field r 'window))
(define (pressure-fraction r) (reading-field r 'fraction))
(define (pressure-positions r) (reading-field r 'positions))
(define (pressure-next-request-estimate r) (reading-field r 'next-request-estimate))

(define (pressure-fields reading)
  "The names a reading reports. A reading carries no recommendation: whether a
   fraction is urgent is a policy question, so the words `urgent', `should-
   compact', `recommend' and `action' are not among them."
  ;; The reading's head is the tag `pressure', not a field.
  (map car (cdr reading)))


;; ---------------------------------------------------------------------------
;; The component
;; ---------------------------------------------------------------------------

(define (component-provides)
  "The components this module provides. assembly.md §Resolution: a module states what
   it provides, and resolution checks the name it was given appears here."
  '(eutopia-token-meter))

(define (component-version)
  "The version this module is."
  "0.1.0")

(define (meter-service meter)
  "What a consumer of this component may call."
  (list 'service
        (cons 'pressure
              (lambda* (session #:key window)
                (pressure session #:window window #:meter meter)))
        (cons 'record-usage!
              (lambda* (session actual #:key (session-key #f))
                (record-usage! session actual #:session-key session-key #:meter meter)))
        (cons 'correction-of (lambda (session) (correction-of session meter)))
        (cons 'surface-tokens surface-tokens)
        (cons 'surface-chars surface-chars)
        (cons 'surface-position-tokens surface-position-tokens)
        (cons 'pressure-fields pressure-fields)
        (cons 'pressure-surface-tokens pressure-surface-tokens)
        (cons 'pressure-window pressure-window)
        (cons 'pressure-positions pressure-positions)
        (cons 'pressure-fraction pressure-fraction)
        (cons 'pressure-next-request-estimate pressure-next-request-estimate)))

(define (token-meter-effect-body ctx config)
  "The component's effect body. The kernel calls it as `(body instance-ctx config)`.

   The meter is created here, in the effect, and provided under the component's key. It
   lives in the provision rather than in a module-level variable, so two loads are two
   meters: the second load must not correct the first one's estimate."
  (let ((meter (meter-make)))
    (ctx-provide ctx 'eutopia-token-meter (meter-service meter))))

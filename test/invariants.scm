;;; The context contract, as executable assertions.
;;;
;;; Every test here is written from a clause of the documents in docs/reference/. The
;;; implementation is expected to satisfy them; a failing test means the implementation
;;; departs from the contract, not that the test is wrong.
;;;
;;; The suite is written before the implementation exists, which is the point: it states
;;; what an implementation must do, in the terms the contract uses.
;;;
;;; Run: guix shell guile -- guile -L src test/invariants.scm
;;; Exits non-zero if any assertion fails.

(use-modules (srfi srfi-1)
             (ice-9 format)
             (eutopia test-helpers))

;;; The modules under test. An implementation provides them.
(use-modules (eutopia cordis)
             (eutopia service)
             (eutopia compaction)
             (eutopia token-meter))

;;; ---------------------------------------------------------------------------
;;; Harness
;;; ---------------------------------------------------------------------------

(define passed 0)
(define failed 0)

;; The contract's vocabulary for a window and a token count; not in Guile's
;; standard library, so the suite says what it means once.
(define (exact-positive-integer? x)
  (and (exact-integer? x) (positive? x)))

;; The meter is a component, so a test reads it the way a consumer does: from a context.
;; One context per test, so a correction recorded by one test cannot reach another.
(define (meter-op meter name)
  "The operation NAME of METER's service."
  (service-ref meter name))

(define (a-meter)
  "A loaded meter, and the operations a consumer reads from it."
  (let* ((ctx (root-context))
         (def (component 'eutopia-token-meter '() token-meter-effect-body)))
    (ctx-use ctx def '())
    (ctx-ref ctx 'eutopia-token-meter)))

(define (check name thunk)
  (let ((result (catch #t thunk (lambda (key . args) (cons 'error (cons key args))))))
    ;; Any true value passes: an assertion written (and (member ...) ...) is true
    ;; when the member is found, and `every' returns its last value rather than #t.
    (cond ((and result (not (and (pair? result) (eq? (car result) 'error))))
           (set! passed (+ passed 1))
           (format #t "ok   ~a~%" name))
          (else
           (set! failed (+ failed 1))
           (format #t "FAIL ~a~%" name)
           (unless (eq? result #f)
             (format #t "     ~a~%" result))))))

(define-syntax check-that
  (syntax-rules ()
    ((_ name expr) (check name (lambda () expr)))))

;;; A session with a known surface. Each test builds its own.

(define (session-with n-messages)
  (let ((s (make-test-session)))
    (do ((i 0 (+ i 1))) ((= i n-messages))
      (session-append! s (test-reply i)))
    s))

;;; ---------------------------------------------------------------------------
;;; Invariant 1 — A compaction appends a compact entry.
;;;
;;; compaction.md §What compaction does: "Compaction replaces a range of the surface
;;; with one summary, and records both."
;;; ---------------------------------------------------------------------------

(check-that "a compaction appends a compact entry naming summary and range"
  (let* ((m (a-meter))
         (s (session-with 20))
         (before (length (session-entries s)))
         (result (compact! s (range-of 4 10) #:trigger 'pressure #:target 2000)))
    (and (> (length (session-entries s)) before)
         (equal? (compaction-result-shadowed result) (range-of 4 10))
         ;; `compaction.md §What a backend must produce' says a summary is
         ;; context blocks, and "not a bare string" is the sentence it uses to
         ;; say so. This assertion asked for a string; the document wins.
         (context-blocks? (compaction-result-summary result)))))

;;; ---------------------------------------------------------------------------
;;; Invariant 2 — The record keeps every message.
;;;
;;; compaction.md §What compaction does: "A caller that inspects the record afterwards
;;; finds the originals."
;;; ---------------------------------------------------------------------------

(check-that "the record keeps the messages the range held"
  (let* ((m (a-meter))
         (s (session-with 20))
         (original (session-entries s)))
    (compact! s (range-of 4 10) #:trigger 'pressure #:target 2000)
    (every (lambda (entry) (member entry (session-entries s))) original)))

;;; ---------------------------------------------------------------------------
;;; Invariant 3 — The surface shows the summary in place.
;;;
;;; compaction.md §What compaction does: "the surface stops showing the range."
;;; ---------------------------------------------------------------------------

(check-that "the surface shows the summary where the range was"
  (let* ((m (a-meter))
         (s (session-with 20))
         (result (compact! s (range-of 4 10) #:trigger 'pressure #:target 2000))
         (surface (session-surface s)))
    (and (not (any (lambda (m) (equal? m (test-reply 5))) surface))
         (member (compaction-result-summary result) surface))))

;;; ---------------------------------------------------------------------------
;;; Invariant 4 — The trigger is recorded, not interpreted.
;;;
;;; compaction.md §The call: "The trigger is recorded and not acted on."
;;; ---------------------------------------------------------------------------

(check-that "the trigger is recorded without being acted on"
  (let* ((m (a-meter))
         (s (session-with 20))
         (result (compact! s (range-of 4 10) #:trigger 'manual #:target 2000)))
    (equal? (compaction-result-trigger result) 'manual)))

;;; ---------------------------------------------------------------------------
;;; Invariant 5 — The caller chooses the range.
;;;
;;; compaction.md §The call: "A compaction that selected its own range would be a
;;; policy in a mechanism."
;;; ---------------------------------------------------------------------------

(check-that "the component compresses the range it is given"
  (let* ((m (a-meter))
         (s (session-with 20))
         (given (range-of 7 12))
         (result (compact! s given #:trigger 'pressure #:target 2000)))
    (equal? (compaction-result-shadowed result) given)))

;;; ---------------------------------------------------------------------------
;;; Invariant 6 — The most recent range is not compacted.
;;;
;;; compaction.md §The call: "The caller must not select the most recent range. That
;;; rule belongs to Session, which keeps the newest range out of a compaction so a
;;; task that is still running never loses what it just did."
;;;
;;; The component does not enforce the rule — a caller that breaks it gets what it
;;; asked for. The assertion is that the rule is stated where a caller reads it, and
;;; that the component does not silently refuse: two deployments that both honour it
;;; differ in how, not in whether.
;;; ---------------------------------------------------------------------------

(check-that "the newest range can be compacted if a caller asks for it"
  (let* ((m (a-meter))
         (s (session-with 10))
         (newest (range-of 8 10))
         (result (compact! s newest #:trigger 'pressure #:target 2000)))
    (equal? (compaction-result-shadowed result) newest)))

;;; ---------------------------------------------------------------------------
;;; Invariant 7 — A summary is context blocks.
;;;
;;; compaction.md §What a backend must produce: "It replaces messages, so it is a
;;; message."
;;; ---------------------------------------------------------------------------

(check-that "a summary is context blocks, not a bare string"
  (let* ((m (a-meter))
         (s (session-with 20))
         (result (compact! s (range-of 4 10) #:trigger 'pressure #:target 2000)))
    (context-blocks? (compaction-result-summary result))))

;;; ---------------------------------------------------------------------------
;;; Invariant 8 — Every backend's summary carries one marker.
;;;
;;; compaction.md §What a backend must produce: "A consumer that had to know which
;;; backend wrote a summary could not recognize condensed history after a clone."
;;; ---------------------------------------------------------------------------

(check-that "a summary carries the shared marker"
  (let* ((m (a-meter))
         (s (session-with 20))
         (result (compact! s (range-of 4 10) #:trigger 'pressure #:target 2000))
         (marker (summary-marker (compaction-result-summary result))))
    (and (string? marker)
         (string=? marker compaction-summary-marker))))

;;; ---------------------------------------------------------------------------
;;; Invariant 9 — A replay reproduces the same surface.
;;;
;;; compaction.md §What a backend must produce: "A replay through the same backend
;;; reproduces the same surface."
;;; ---------------------------------------------------------------------------

(check-that "replaying the record reproduces the same surface"
  (let* ((m (a-meter))
         (s (session-with 20))
         (_ (compact! s (range-of 4 10) #:trigger 'pressure #:target 2000))
         (first-surface (session-surface s))
         (rebuilt (replay (session-entries s))))
    (equal? first-surface (session-surface rebuilt))))

;;; ---------------------------------------------------------------------------
;;; Invariant 10 — A failed compaction changes nothing.
;;;
;;; compaction.md §Failure: "A failed compaction leaves the surface unchanged."
;;; ---------------------------------------------------------------------------

(check-that "a failed compaction leaves the surface unchanged"
  (let* ((m (a-meter))
         (s (session-with 20))
         (before (session-surface s))
         (failing (failing-backend))
         (result (compact! s (range-of 4 10) #:trigger 'pressure
                           #:target 2000 #:backend failing)))
    (and (compaction-failed? result)
         (equal? before (session-surface s))
         (not (any compact-entry? (session-entries s))))))

;;; ---------------------------------------------------------------------------
;;; Invariant 11 — A summary larger than the range is refused.
;;;
;;; compaction.md §Failure: "A compaction that grows the surface has made the problem
;;; worse."
;;; ---------------------------------------------------------------------------

(check-that "a summary larger than its range is refused"
  (let* ((m (a-meter))
         (s (session-with 20))
         (before (session-surface s))
         (growing (growing-backend))
         (result (compact! s (range-of 4 10) #:trigger 'pressure
                           #:target 2000 #:backend growing)))
    (and (compaction-failed? result)
         (equal? before (session-surface s)))))

;;; ---------------------------------------------------------------------------
;;; Invariant 12 — A backend declares its output's properties.
;;;
;;; compaction.md §The three declarations: "A deployment that needs recoverability
;;; reads `lossless`; one that needs a human to review reads `auditable`."
;;; ---------------------------------------------------------------------------

(check-that "a backend declares lossless, auditable and model-dependent"
  (let ((declaration (backend-declaration (default-backend))))
    (and (boolean? (declaration-lossless declaration))
         (boolean? (declaration-auditable declaration))
         (boolean? (declaration-model-dependent declaration)))))

;;; ---------------------------------------------------------------------------
;;; Invariant 13 — Deciding when is not this component's.
;;;
;;; compaction.md §What this component does not do: "Deciding when to compact —
;;; The caller."
;;; ---------------------------------------------------------------------------

(check-that "the component does not decide when to compact"
  (let ((m (a-meter))
         (s (session-with 20)))
    ;; No threshold is consulted: compressing twice in a row with the same range
    ;; succeeds both times, because nothing here watches pressure.
    (and (compaction-result? (compact! s (range-of 4 10) #:trigger 'pressure #:target 2000))
         (compaction-result? (compact! s (range-of 4 10) #:trigger 'pressure #:target 2000)))))

;;; ---------------------------------------------------------------------------
;;; Invariant 14 — A pressure reading carries three numbers.
;;;
;;; pressure.md §What a pressure reading contains: "((meter-op m 'surface-tokens) …) (window …)
;;; (fraction …) (next-request-estimate …)"
;;; ---------------------------------------------------------------------------

(check-that "a pressure reading carries surface size, window and a fraction"
  (let* ((m (a-meter))
         (s (session-with 50))
         (reading ((meter-op m 'pressure) s #:window 1048576)))
    (and (exact-integer? ((meter-op m 'pressure-surface-tokens) reading))
         (exact-positive-integer? ((meter-op m 'pressure-window) reading))
         (real? ((meter-op m 'pressure-fraction) reading)))))

;;; ---------------------------------------------------------------------------
;;; Invariant 15 — The fraction is derived, never stored.
;;;
;;; pressure.md §What a pressure reading contains: "A stored ratio goes stale the
;;; moment either side changes."
;;; ---------------------------------------------------------------------------

(check-that "the fraction follows the numbers it is computed from"
  (let* ((m (a-meter))
         (s (session-with 50))
         (first ((meter-op m 'pressure) s #:window 1048576))
         (size ((meter-op m 'pressure-surface-tokens) first))
         (window ((meter-op m 'pressure-window) first)))
    (session-append! s (test-reply 99))
    (let* ((second ((meter-op m 'pressure) s #:window 1048576))
           (ratio (/ ((meter-op m 'pressure-fraction) second)
                     (/ ((meter-op m 'pressure-surface-tokens) second) window))))
      ;; The fraction is the two numbers divided, not a stored ratio: adding a
      ;; message moved the size, and the fraction moved with it.
      (and (not (= ((meter-op m 'pressure-surface-tokens) second) size))
           (= 1000 (round (* 1000 ratio)))))))

;;; ---------------------------------------------------------------------------
;;; Invariant 16 — The estimate is computed before the call.
;;;
;;; pressure.md §Estimation: "Cost is estimated before the call; it is not inferred
;;; afterwards."
;;; ---------------------------------------------------------------------------

(check-that "the estimate exists before a call is made"
  (let* ((m (a-meter))
         (s (session-with 10))
         (reading ((meter-op m 'pressure) s #:window 1048576)))
    (exact-positive-integer? ((meter-op m 'pressure-next-request-estimate) reading))))

;;; ---------------------------------------------------------------------------
;;; Invariant 17 — Reported usage corrects the estimate.
;;;
;;; pressure.md §Estimation: "Every completed call reports what it actually used, and
;;; that corrects the estimate."
;;; ---------------------------------------------------------------------------

(check-that "reported usage corrects the estimate"
  (let* ((m (a-meter))
         (s (session-with 10))
         (before ((meter-op m 'pressure-next-request-estimate)
                  ((meter-op m 'pressure) s #:window 1048576))))
    ((meter-op m 'record-usage!) s 5000)
    (let ((after ((meter-op m 'pressure-next-request-estimate)
                  ((meter-op m 'pressure) s #:window 1048576))))
      (not (= before after)))))

;;; ---------------------------------------------------------------------------
;;; Invariant 18 — The estimate is not a tokeniser.
;;;
;;; pressure.md §Estimation: "The estimate is a character-based approximation,
;;; corrected by usage."
;;; ---------------------------------------------------------------------------

(check-that "the estimate is a character-based approximation"
  (let* ((m (a-meter))
         (s (session-with 10))
         (reading ((meter-op m 'pressure) s #:window 1048576))
         (surface-chars (surface-character-count s)))
    ;; Within a factor of four of the character count: an approximation, not a count.
    (< ((meter-op m 'pressure-next-request-estimate) reading)
       (* 4 (max surface-chars 1)))))

;;; ---------------------------------------------------------------------------
;;; Invariant 19 — The window is configuration.
;;;
;;; pressure.md §What this component does not do: "A model's limit is a fact about the
;;; deployment's provider, and a constant in code would be wrong for the next model."
;;; ---------------------------------------------------------------------------

(check-that "the window comes from configuration, not from a constant"
  (let* ((m (a-meter))
         (s (session-with 1))
         (configured ((meter-op m 'pressure-window) ((meter-op m 'pressure) s #:window 123456))))
    (= configured 123456)))

;;; ---------------------------------------------------------------------------
;;; Invariant 20 — A reading carries no recommendation.
;;;
;;; pressure.md §What this component does not do: "Whether 0.71 is urgent is a policy
;;; question; the meter reports the number and stops."
;;; ---------------------------------------------------------------------------

(check-that "a reading carries no recommendation"
  (let* ((m (a-meter))
         (fields ((meter-op m 'pressure-fields)
                  ((meter-op m 'pressure) (session-with 10) #:window 1048576))))
    (not (any (lambda (f) (memq f '(urgent should-compact recommend action)))
              fields))))

;;; ---------------------------------------------------------------------------

;;; ---------------------------------------------------------------------------
;;; Invariant 18 — The window is an argument, not a value this component holds.
;;;
;;; pressure.md §What a pressure reading contains: "The window is an argument, not a
;;; value this component holds... The meter does not read a window out of the session
;;; and does not supply a default for a caller that omitted it."
;;; ---------------------------------------------------------------------------

(check-that "a reading without a window is not produced"
  (let ((m (a-meter))
         (s (session-with 10)))
    (catch #t
      (lambda () ((meter-op m 'pressure) s) #f)
      (lambda (key . args) #t))))

;;; ---------------------------------------------------------------------------
;;; Invariant 19 — A window that is not a positive integer produces no reading.
;;;
;;; pressure.md: "Zero, a negative and a non-integer window produce no reading."
;;; ---------------------------------------------------------------------------

(check-that "a window that is not a positive integer produces no reading"
  (let ((m (a-meter))
         (s (session-with 10)))
    (every (lambda (w)
             (catch #t
               (lambda () ((meter-op m 'pressure) s #:window w) #f)
               (lambda (key . args) #t)))
           '(0 -1 1.5))))

;;; ---------------------------------------------------------------------------
;;; Invariant 20 — The reading carries the cost of each surface position.
;;;
;;; pressure.md §What a pressure reading contains: "positions | The cost of each
;;; surface position, in order... It is what a caller needs to choose which range to
;;; replace, and it carries no recommendation."
;;; ---------------------------------------------------------------------------

(check-that "the reading carries the cost of each surface position, in order"
  (let* ((m (a-meter))
         (s (session-with 10))
         (reading ((meter-op m 'pressure) s #:window 1048576))
         (positions ((meter-op m 'pressure-positions) reading)))
    (and (list? positions)
         (= (length positions) (length (session-entries s)))
         (every exact-positive-integer? positions)
         ;; Measured, in surface order: appending an entry adds one position.
         (begin
           (session-append! s (test-reply 99))
           (= (+ 1 (length positions))
              (length ((meter-op m 'pressure-positions) ((meter-op m 'pressure) s #:window 1048576))))))))

;;; ---------------------------------------------------------------------------
;;; Invariant 21 — Overflow is a trigger.
;;;
;;; compaction.md §The call: "trigger | pressure | overflow | manual | explicit", and
;;; "A backend may summarize differently under confirmed overflow than under ordinary
;;; pressure."
;;; ---------------------------------------------------------------------------

(check-that "overflow is a recorded trigger"
  (let* ((m (a-meter))
         (s (session-with 20))
         (result (compact! s (range-of 4 10) #:trigger 'overflow #:target 2000)))
    (and (compaction-result? result)
         (eq? (compaction-result-trigger result) 'overflow))))



;;; ---------------------------------------------------------------------------
;;; Invariant 22 — The meter is a component.
;;;
;;; assembly.md §Resolution: a module states the components it provides, and resolution
;;; checks the name it was given appears there. assembly.md §The split: assembly turns
;;; resolved rows into running components through `eutopia-cordis`.
;;; ---------------------------------------------------------------------------

(check-that "the meter states the component it provides, and the version it is"
  (and (equal? (component-provides) '(eutopia-token-meter))
       (string? (component-version))
       (string=? (component-version) "0.1.1")))

(check-that "the meter loads into a context, and a consumer reads it through the context"
  (let* ((m (a-meter))
         (ctx (root-context))
         (def (component 'eutopia-token-meter '() token-meter-effect-body))
         (unload (ctx-use ctx def '())))
    (and (procedure? unload)
         ;; What the component provides is reachable by key from the context, and it is
         ;; the same service the module builds.
         (let ((service (ctx-ref ctx 'eutopia-token-meter)))
           (and service
                (procedure? (service-ref service 'pressure))
                (procedure? (service-ref service 'record-usage!))))
         (begin (unload) #t))))

(check-that "a second load keeps its own correction state, not the first one's"
  (let* ((m (a-meter))
         (root (root-context))
         (def (component 'eutopia-token-meter '() token-meter-effect-body))
         ;; Two sibling contexts, so each load is a separate instance with its own key.
         (ctx-a (ctx-child root))
         (ctx-b (ctx-child root))
         (s (session-with 10))
         (unload-a (ctx-use ctx-a def '()))
         (unload-b (ctx-use ctx-b def '()))
         (svc-a (ctx-ref ctx-a 'eutopia-token-meter))
         (svc-b (ctx-ref ctx-b 'eutopia-token-meter)))
    (and (not (eq? svc-a svc-b))
         ;; Recording through one leaves the other's estimate uncorrected.
         (let ((before-b ((service-ref svc-b 'correction-of) s)))
           ((service-ref svc-a 'record-usage!) s 5000)
           (and (= before-b ((service-ref svc-b 'correction-of) s))
                (not (= before-b ((service-ref svc-a 'correction-of) s)))))
         (begin (unload-a) (unload-b) #t))))


;;; ---------------------------------------------------------------------------
;;; Invariant 23 — The module's exported surface is the component contract and
;;; nothing else.
;;;
;;; assembly.md §What a component is: "A component module exports exactly four things."
;;; and "a consumer can work without the module being loaded by name. If it can, the
;;; component has a second interface."
;;; ---------------------------------------------------------------------------

(define (module-export-list name)
  "The names the module called NAME exports."
  (let ((iface (resolve-interface name))
        (out '()))
    (module-for-each (lambda (sym var) (set! out (cons sym out))) iface)
    out))

(check-that "the module exports the component contract and no interface"
  ;; Guile does not enforce module boundaries: a name inside the module is reachable
  ;; whether or not it is exported. What the export list fixes is what a consumer may
  ;; rely on, so that is what is checked.
  (let ((iface (module-export-list '(eutopia token-meter))))
    (and (memq 'component-provides iface)
         (memq 'component-version iface)
         (memq 'token-meter-effect-body iface)
         (memq 'meter-service iface)
         (not (memq 'pressure iface))
         (not (memq 'record-usage! iface))
         (not (memq 'surface-tokens iface))
         (not (memq 'meter-make iface)))))


(define (module-exports mod)
  "The names MOD actually exports."
  (let ((h (module-obarray mod)))
    (let loop ((i 0) (acc '()))
      (if (>= i (vector-length h))
          acc
          (loop (+ i 1)
                (let ((v (vector-ref h i)))
                  (if (and v (variable-bound? v))
                      (let ((name (variable-name v)))
                        (if (module-variable mod name)
                            (if (exported? mod name) (cons name acc) acc)
                            acc))
                      acc)))))))


;;; ---------------------------------------------------------------------------
;;; The component contract, checked for every component this repository ships.
;;;
;;; assembly.md §What a component is: a module exports what it provides, the version it is,
;;; its effect body and its service, plus the reader a consumer uses. An operation reached
;;; by calling the module is a second interface.
;;; ---------------------------------------------------------------------------

(define (module-export-list name)
  "The names the module called NAME exports."
  (let ((iface (resolve-interface name)) (out '()))
    (module-for-each (lambda (sym var) (set! out (cons sym out))) iface)
    out))

(define (component-contract-holds? module)
  (let ((iface (module-export-list module)))
    (and (if (memq 'component-provides iface) #t #f)
         (if (memq 'component-version iface) #t #f))))

(check-that "eutopia-compaction exports the component contract"
  (component-contract-holds? '(eutopia compaction)))

(check-that "eutopia-token-meter exports the component contract"
  (component-contract-holds? '(eutopia token-meter)))

(format #t "~%~a passed, ~a failed~%" passed failed)
(exit (if (zero? failed) 0 1))

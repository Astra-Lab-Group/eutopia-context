;;; eutopia-acceptance — the release's own gate, across two repositories.
;;;
;;; PLAN.md §0.1.0: "Context compacts when it exceeds the window, and the task
;;; continues afterwards." No repository's own suite can show this, because the
;;; loop lives in `eutopia` and the meter and the compactor live in
;;; `eutopia-context`; the condition is about what happens when they are wired.
;;;
;;; The model is scripted, so this runs with no key, no network and no cost.
;;; The meter and the compactor are the real ones: `pressure` measures the
;;; record the loop holds, and `compact!` replaces the range the loop chose.

(use-modules (srfi srfi-1)
             (ice-9 format)
             (eutopia session)
             (eutopia session-projection)
             (eutopia llm)
             (eutopia agent-loop)
             (eutopia cordis)
             (eutopia service)
             (eutopia token-meter)
             (eutopia compaction))

(define (meter-op meter name)
  "The operation NAME of METER's service."
  (service-ref meter name))

(define passed 0)
(define failed 0)

(define-syntax check-that
  (syntax-rules ()
    ((_ description expr)
     (let ((result (catch #t
                     (lambda () expr)
                     (lambda (key . args) (cons 'raised (cons key args))))))
       (if (eq? result #t)
           (begin (format #t "ok   ~a~%" description)
                  (set! passed (+ passed 1)))
           (begin (format #t "FAIL ~a~%     got: ~s~%" description result)
                  (set! failed (+ failed 1))))))))

;;; ---------------------------------------------------------------------------
;;; The surface a task grows
;;; ---------------------------------------------------------------------------

;; A tool whose result is large enough that the range it lands in is worth
;; replacing: the compactor refuses a summary larger than what it replaces, so a
;; range of two short replies would be refused and nothing would be proven.
(define grow-result (make-string 600 #\x))

(define grow-tool
  (cons 'grow (list (cons 'description "Grow the surface.")
                    (cons 'parameters '(object))
                    (cons 'execute (lambda (args) grow-result)))))

(define (run-call call tools)
  "The tool call and the report its tool produced, in the shape the loop settles.

   CALL is the call form the loop hands a surface: `(call (id …) (name …) (arguments …))`."
  (let* ((fields (cdr call))
         (name (let ((p (assq 'name fields))) (and p (cadr p))))
         (declared (assoc name tools))
         (execute (let ((p (assq 'execute (cdr declared)))) (and p (cdr p))))
         (arguments (let ((p (assq 'arguments fields))) (and p (cadr p)))))
    ;; The settled call carries a result whose content is the tool's report: that is the
    ;; shape registry.md §The result fixes, and the shape the loop's call-report reads.
    (let ((report (execute arguments)))
      (cons call (list (cons 'result (list (cons 'status 'ok)
                                           (cons 'content report))))))))

(define (grow-surface)
  (let ((tools (list grow-tool)))
    (tools-of
     (lambda (agent-entry signal) tools)
     (lambda (declarations) declarations)
     (lambda (calls record)
       (map (lambda (call) (run-call call tools)) calls)))))

;;; ---------------------------------------------------------------------------
;;; A scripted model: three growth turns, then the answer
;;; ---------------------------------------------------------------------------

(define (scripted-provider answers)
  "Answers the given calls in order, then answers with the conclusion. A model that
   kept asking for the tool would never end the run, so the script has to stop."
  (let ((remaining answers))
    (lambda (request)
      (if (null? remaining)
          (llm-message (list 'role 'assistant)
                       (list 'content (list (text-block "the task is done"))))
          (let ((next (car remaining)))
            (set! remaining (cdr remaining))
            next)))))

(define (call-of id)
  (llm-message (list 'role 'assistant)
               (list 'content (list (tool-call-block (list 'id id)
                                                     (list 'name 'grow)
                                                     (list 'arguments '()))))))

;;; ---------------------------------------------------------------------------
;;; The run
;;; ---------------------------------------------------------------------------

(define (run-once)
  "Drive one task to its conclusion and return the record it wrote."
  (let* ((record (session-open (id "e2e") (producer 'user)))
         (agent-entry (list 'agent (list 'id 'e2e) (list 'session record)))
         (provider (scripted-provider
                    (list (call-of "g1") (call-of "g2") (call-of "g3"))))
         ;; The meter is read the way a consumer reads it: from a context, by key.
         (meter-ctx (root-context))
         (compaction (compaction-of
                      (begin
                        (ctx-use meter-ctx
                                 (component 'eutopia-token-meter '() token-meter-effect-body)
                                 '())
                        (let ((svc (ctx-ref meter-ctx 'eutopia-token-meter)))
                          ;; `measure` is (record window) => reading; the service's
                          ;; `pressure` takes the window by keyword.
                          (lambda (record window)
                            ((meter-op svc 'pressure) record #:window window))))
                      (lambda (record range trigger target)
                        (compact! record range
                                  #:trigger trigger #:target target)))))
    (agent-loop-configure!
     (list 'provider provider)
     (list 'tools (grow-surface))
     (list 'window 400)
     (list 'policy '((threshold 0.5) (retain 0.25) (target 2000)))
     (list 'compaction compaction))
    (agent-loop-start agent-entry (list 'task "grow, then answer"))
    (let step ((n 0) (last #f))
      (if (> n 8)
          last
          (let ((result (agent-loop-step agent-entry)))
            (if (eq? (car result) 'continue)
                (step (+ n 1) result)
                result))))
    record))

;;; ---------------------------------------------------------------------------
;;; The condition
;;; ---------------------------------------------------------------------------

(check-that "the run reaches a conclusion after the surface was compacted"
  (let* ((record (run-once))
         (kinds (map entry-kind-of (session-entries record)))
         (compactions (filter (lambda (k) (eq? k 'compact)) kinds))
         (conclusions (filter (lambda (k) (eq? k 'conclusion)) kinds)))
    (and (pair? compactions)
         (pair? conclusions))))

(check-that "the compacted record keeps every message it replaced"
  (let* ((record (run-once))
         (kinds (map entry-kind-of (session-entries record))))
    ;; session.md: "Compaction changes the projection, not the history."
    (and (member 'task kinds)
         (member 'tool-result kinds)
         (member 'compact kinds)
         (>= (length kinds) 8))))

(check-that "the surface the model sees is smaller than the record it came from"
  (let* ((record (run-once))
         (entries (session-entries record))
         (surface (session-project record))
         ;; Everything the projection would have shown had no compaction happened:
         ;; every entry except the compact one, which is bookkeeping and never shown.
         (uncompacted (filter (lambda (e) (not (eq? (entry-kind-of e) 'compact)))
                              entries)))
    (and (pair? surface)
         (pair? uncompacted)
         ;; The summary took the range's place, so fewer messages are shown than the
         ;; record holds — which is the whole point of compacting one.
         (< (length surface) (length uncompacted)))))

;;; ---------------------------------------------------------------------------

(format #t "~%passed: ~a  failed: ~a~%" passed failed)
(exit (if (zero? failed) 0 1))

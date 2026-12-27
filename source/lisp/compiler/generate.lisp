;;; *******************************************************************************************
;;;
;;;     Name :      generate.lisp
;;;     Purpose :   The compiler's second half : the tree that analyse.lisp made becomes instructions.
;;;     Date :      27th December 2026
;;;     Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
;;;
;;; *******************************************************************************************
;;;
;;;     The registers and calls are as documents/development/design.md says. Every variable has a slot in
;;;     the frame, and values are worked out in a0. "where" is what is wanted of a node :
;;;
;;;         effect      nothing
;;;         value       its value in a0
;;;         multi       all its values, and how many in a7
;;;         tail        the same, and return from the function with them
;;;
;;;     Offsets that aren't known until the end are (slot n), (over n) for the arguments that came on the
;;;     stack, and (constant n).

(defvar *code* nil)                                     ; instructions, the last first
(defvar *late* nil)                                     ; functions that make the parts that are seldom needed
(defvar *constants* nil)
(defvar *next* 0)                                       ; the next free slot
(defvar *most* 0)
(defvar *out* 0)                                        ; words needed for arguments that go on the stack
(defvar *cleanups* nil)                                 ; what has to be undone to leave here
(defvar *errors* nil)                                   ; (kind . label), as a function needs each only once

(defmacro emit (&rest instructions)
  `(progn ,@(mapcar (lambda (i) `(push ,(list 'quasiquote i) *code*)) instructions)))
(defun emit-label (l) (push l *code*))
(defmacro later (&rest body) `(push (lambda () ,@body) *late*))

(defun new-slot ()
  (prog1 *next* (incf *next*) (when (> *next* *most*) (setq *most* *next*))))

(defmacro with-slots (&rest body) `(let ((*next* *next*)) ,@body))

(defun constant-index (c)
  (or (position c *constants* :test #'same-constant)
      (progn (setq *constants* (append *constants* (list c))) (- (length *constants*) 1))))

(defun same-constant (a b)                              ; equal strings are shared, but not lists
  (or (eql a b) (and (stringp a) (stringp b) (string= a b))))

;;; The kernel. The order is the C's : source/components/kernel/include/kernel_module.h

(defconstant +thread-limit+ 0)                          ; the lowest that sp may be, or -1 to interrupt it
(defconstant +thread-values+ 16)                        ; the fifth value and on
(defconstant +thread-kernel+ 80)

(let ((n 0))
  (dolist (k '(allocate arguments poll catch uncatch throw rethrow bind unbind rest type-error unbound service apply applied))
    (setf (get k 'kernel) n) (incf n)))

(defun call-kernel (name)
  (emit (lw t1 ,(+ +thread-kernel+ (* 4 (get name 'kernel))) s1) (jalr ra 0 t1)))

(defun error-label (kind value)                         ; where to go when a0 (or a1) is the wrong type
  (let* ((key (list kind value)) (known (assoc key *errors* :test #'equal)))
    (if known (cdr known)
        (let ((l (gensym)))
          (push (cons key l) *errors*)
          (later (emit-label l)
                 (when (eq value 'a1) (emit (addi a0 a1 0)))
                 (load-constant 'a1 kind)
                 (call-kernel 'type-error))
          l))))

;;; Loading things that need no working out

(defun immediate (c)                                    ; the word for a constant that isn't in memory, or nil
  (cond ((integerp c) (if (and (>= c -1073741824) (< c 1073741824)) (+ (* c 2) 1) nil))
        ((characterp c) (+ (* (char-code c) 256) 2))
        (t nil)))

(defun load-object (r c)                                ; a constant that is in the function's list
  (let ((k (constant-index c)))
    (if (fn-closed *fn*)
        (emit (lw a4 4 s0) (lw ,r (constant ,k) a4))
        (emit (lw ,r (constant ,k) s0)))))

(defun load-constant (r c)
  (cond ((null c) (emit (addi ,r s2 0)))
        ((immediate c) (emit (li ,r ,(immediate c))))
        (t (load-object r c))))

(defun closed-offset (v) (+ 8 (* 4 (position v (fn-closed *fn*)))))

(defun load-cell (r v)                                  ; what is in the variable's slot : its value, or its box
  (if (eq (var-fn v) *fn*)
      (emit (lw ,r (slot ,(var-slot v)) sp))
      (emit (lw ,r ,(closed-offset v) s0))))

(defun load-var (r v)
  (load-cell r v)
  (when (var-boxed v) (emit (lw ,r 0 ,r))))

(defun simple (node) (or (eq (car node) 'const) (eq (car node) 'local)))
(defun steady (node)                                    ; simple, and nothing can change it meanwhile
  (or (eq (car node) 'const) (and (eq (car node) 'local) (not (var-assigned (cadr node))))))
(defun load-simple (r node)
  (if (eq (car node) 'const) (load-constant r (cadr node)) (load-var r (cadr node))))

(defun save (r slot) (emit (sw ,r (slot ,slot) sp)))
(defun restore (r slot) (emit (lw ,r (slot ,slot) sp)))

(defun every-one (f l) (dolist (x l t) (unless (funcall f x) (return nil))))

;;; Work out some nodes, and put them in the registers given, or on the stack when those run out.

(defun generate-arguments (nodes registers)
  (with-slots
    (let ((all-simple (every-one #'simple nodes)) (places nil) (n 0) (left (length nodes)))
      (dolist (node nodes)
        (decf left)
        (cond ((or all-simple (steady node)) (push node places))
              ((and (= left 0) registers (= n 0)) (generate node 'value) (push 'here places))
              (t (generate node 'value)
                 (if (and (= left 0) (< n (length registers)))
                     (push 'here places)
                     (let ((s (new-slot))) (save 'a0 s) (push s places)))))
        (incf n))
      (setq places (nreverse places))
      ;; The last one may be in a0, and has to be moved before a0 is wanted for the first
      (setq n 0)
      (dolist (p places)
        (when (and (eq p 'here) (> n 0)) (emit (addi ,(nth n registers) a0 0)))
        (incf n))
      ;; Those for the stack go by way of a5, as they are loaded
      (setq n 0)
      (dolist (p places)
        (let ((r (or (nth n registers) 'a5)))
          (cond ((eq p 'here) nil)
                ((integerp p) (restore r p))
                (t (load-simple r p)))
          (when (>= n (length registers))
            (emit (sw a5 ,(* 4 (- n (length registers))) sp))
            (setq *out* (max *out* (+ 1 (- n (length registers)))))))
        (incf n)))))

;;; Finishing : there is one value, in a0

(defun finish (where)
  (case where
    (multi (emit (li a7 1)))
    (tail (emit (li a7 1)) (emit-return))))

(defun emit-return () (emit (return)))                  ; becomes the end of the function, when its size is known

(defun not-tail (where) (if (eq where 'tail) 'multi where))
(defun finish-multi (where) (when (eq where 'tail) (emit-return)))

(defun generate (node where)
  (funcall (or (get (car node) 'generator) (error "no generator for" (car node))) node where))

(defmacro define-generator (name (node where) &rest body)
  `(setf (get ',name 'generator) (lambda (,node ,where) ,@body)))

(define-generator const (node where)
  (unless (eq where 'effect) (load-constant 'a0 (cadr node)) (finish where)))
(define-generator local (node where)
  (unless (eq where 'effect) (load-var 'a0 (cadr node)) (finish where)))

(define-generator global (node where)
  (let ((l (gensym)) (s (cadr node)))
    (load-constant 'a0 s)
    (emit (lw a0 0 a0) (li a5 10) (beq a0 a5 ,l))
    (later (emit-label l) (load-constant 'a0 s) (call-kernel 'unbound))
    (finish where)))

;;; Storing in something that may be old marks its card : the byte at s5 + bits 10 to 23 of the address.
;;; For something new that is a card which has nothing to do with it, and does no harm.

(defun mark-card (r) (emit (slli a5 ,r 8) (srli a5 a5 18) (add a5 a5 s5) (sb zero 0 a5)))

(defun emit-store (value offset base)
  (emit (sw ,value ,offset ,base))
  (mark-card base))

(define-generator set-local (node where)
  (let ((v (cadr node)))
    (generate (caddr node) 'value)
    (cond ((var-boxed v) (load-cell 'a1 v) (emit-store 'a0 0 'a1))
          (t (save 'a0 (var-slot v))))
    (finish where)))

(define-generator set-global (node where)
  (generate (caddr node) 'value)
  (load-constant 'a1 (cadr node))
  (emit-store 'a0 0 'a1)
  (finish where))

(define-generator function (node where)
  (let ((s (cadr node)))
    (load-constant 'a0 s)
    (emit (lw a0 4 a0))
    (finish where)))

(define-generator progn (node where)
  (let ((l (cdr node)))
    (while (cdr l) (generate (pop l) 'effect))
    (generate (car l) where)))

;;; Tests. They go to no when it is false, and otherwise carry on.

(defun generate-test (node no)
  (cond ((eq (car node) 'const) (unless (cadr node) (emit (j ,no))))
        ((and (eq (car node) 'if) (equal (cadddr node) '(const nil)))
         (generate-test (cadr node) no) (generate-test (caddr node) no))
        ((and (eq (car node) 'call) (member (cadr node) '(not null)) (= (length node) 3))
         (let ((yes (gensym)))
           (generate-test (caddr node) yes) (emit (j ,no)) (emit-label yes)))
        ((and (eq (car node) 'call) (get (cadr node) 'tester) (= (length (cddr node)) (car (get (cadr node) 'tester))))
         (funcall (cadr (get (cadr node) 'tester)) (cddr node) no))
        (t (generate node 'value) (emit (beq a0 s2 ,no)))))

(define-generator if (node where)
  (let ((no (gensym)) (end (gensym)))
    (generate-test (cadr node) no)
    (generate (caddr node) where)
    (unless (eq where 'tail) (emit (j ,end)))
    (emit-label no)
    (generate (cadddr node) where)
    (emit-label end)))

;;; Variables

(defun allocate (size)                                  ; size bytes, at a5. a0 to a3 are kept
  (let ((slow (gensym)) (back (gensym)))
    (emit (addi a5 s3 0) (addi s3 s3 ,size) (bltu s4 s3 ,slow))
    (emit-label back)
    (later (emit-label slow) (emit (li t0 ,size)) (call-kernel 'allocate) (emit (j ,back)))))

(defun start-var (v)                                    ; a0 is its first value
  (when (var-boxed v)
    (allocate 8)
    (emit (sw a0 0 a5) (sw s2 4 a5) (addi a0 a5 0)))
  (unless (var-slot v) (setf (var-slot v) (new-slot)))
  (save 'a0 (var-slot v)))

(define-generator let (node where)
  (with-slots
    (let ((vars (cadr node)) (slots nil))
      (dolist (n (caddr node))
        (generate n 'value)
        (start-var (pop vars)))
      (generate (cadddr node) where))))

(defun with-cleanup (cleanup body)                      ; body leaves its values as multi
  (let ((*cleanups* (cons cleanup *cleanups*))) (funcall body))
  (funcall cleanup))

(define-generator bind (node where)
  (let ((symbols (cadr node)) (n (length (cadr node))))
    (dolist (value (caddr node))
      (generate value 'value)
      (load-constant 'a1 (pop symbols))
      (call-kernel 'bind))
    (with-cleanup (lambda () (emit (li t0 ,n)) (call-kernel 'unbind))
                  (lambda () (generate (cadddr node) (not-tail where))))
    (finish-multi where)))

;;; Calls

(defun poll ()                                          ; may the thread go on ?
  (let ((slow (gensym)) (back (gensym)))
    (emit (lw a5 ,+thread-limit+ s1) (bltu sp a5 ,slow))
    (emit-label back)
    (later (emit-label slow) (call-kernel 'poll) (emit (j ,back)))))

(defun emit-call (n where)                              ; the function is in t0
  (emit (li a7 ,n))
  (cond ((and (eq where 'tail) (<= n 4)) (emit (leave) (lw t1 0 t0) (jalr zero 0 t1)))
        (t (emit (lw t1 0 t0) (jalr ra 0 t1)) (finish-multi where))))

(define-generator call (node where)
  (let* ((name (cadr node)) (nodes (cddr node)) (p (get name 'primitive)) (n (length nodes)))
    (cond ((get name 'folder)
           (let ((new (funcall (get name 'folder) node)))
             (if (equal new node) (generate-call name nodes n p where) (generate new where))))
          (t (generate-call name nodes n p where)))))

(defun generate-call (name nodes n p where)
  (cond ((and p (= n (car p)))
         (funcall (cadr p) nodes)
         (finish where))
        ((and (get name 'tester) (= n (car (get name 'tester))))
         (generate (list 'if (list* 'call name nodes) '(const t) '(const nil)) where))
        (t (generate-arguments nodes '(a0 a1 a2 a3))
           (load-constant 't2 name)
           (emit (lw t0 4 t2))
           (emit-call n where))))

(define-generator funcall (node where)                  ; a function, or a symbol that has one
  (let ((nodes (cddr node)) (f (cadr node)))
    (with-slots
      (let ((s (new-slot)) (ok (gensym)) (slow (gensym)))
        (generate f 'value) (save 'a0 s)
        (generate-arguments nodes '(a0 a1 a2 a3))
        (emit (lw t0 (slot ,s) sp))
        (unless (or (eq (car f) 'lambda) (eq (car f) 'function))
          (emit (andi a5 t0 7) (addi a5 a5 -4) (bne a5 zero ,slow) (lbu a5 -4 t0) (addi a5 a5 -14) (bne a5 zero ,slow))
          (emit-label ok)
          (later (emit-label slow)                      ; anything but a symbol calls something that says so
                 (emit (addi t2 t0 0) (andi a5 t0 7) (addi a5 a5 -4))
                 (let ((bad (gensym)))
                   (emit (bne a5 zero ,bad) (lbu a5 -4 t0) (addi a5 a5 -6) (bne a5 zero ,bad) (lw t0 4 t2) (j ,ok))
                   (emit-label bad)
                   (emit (addi a0 t0 0)) (load-constant 'a1 'function) (call-kernel 'type-error))))
        (emit-call (length nodes) where)))))

;;; Closures : entry, the function that has the constants, and then what is closed over

(defun make-closure (fn)                                ; in a0
  (load-constant 'a0 fn)
  (when (fn-closed fn)
    (let* ((slots (+ 2 (length (fn-closed fn)))) (n 8))
      (allocate (ash (ash (+ slots 2) -1) 3))
      (emit (li a4 ,(+ (* slots 256) 14)) (sw a4 0 a5) (addi a5 a5 4)
            (lw a4 0 a0) (sw a4 0 a5) (sw a0 4 a5) (addi a0 a5 0))
      (dolist (v (fn-closed fn)) (emit (sw s2 ,n a0)) (incf n 4))
      (when (= (logand slots 1) 0) (emit (sw s2 ,n a0))))))

(defun fill-closure (fn)                                ; the one in a0. fresh or not, as it may have been moved
  (let ((n 8))
    (dolist (v (fn-closed fn))
      (load-cell 'a1 v)
      (emit (sw a1 ,n a0))
      (incf n 4))
    (when (fn-closed fn) (mark-card 'a0))))

(define-generator lambda (node where)
  (generate-function (cadr node))
  (make-closure (cadr node))
  (fill-closure (cadr node))
  (finish where))

(define-generator labels (node where)
  (with-slots
    (let ((vars (cadr node)))
      (dolist (f (caddr node)) (generate-function f) (make-closure f) (start-var (pop vars)))
      (setq vars (cadr node))
      (dolist (f (caddr node))
        (when (fn-closed f) (load-var 'a0 (car vars)) (fill-closure f))
        (pop vars))
      (generate (cadddr node) where))))

;;; Loops and ways out

(define-generator while (node where)
  (let ((again (gensym)) (end (gensym)))
    (emit-label again)
    (generate-test (cadr node) end)
    (generate (caddr node) 'effect)
    (poll)
    (emit (j ,again))
    (emit-label end)
    (generate '(const nil) where)))

(defun leave-to (cleanups)                              ; undo everything between here and there
  (let ((l *cleanups*))
    (while (not (eq l cleanups))
      (let ((*cleanups* (cdr l))) (funcall (car l)))
      (setq l (cdr l)))))

;;; catch returns twice : with 0 in t1, and with 1 and the values when something is thrown to it.

(defun with-catch (landed body)                         ; the tag is in a0
  (call-kernel 'catch)
  (emit (bne t1 zero ,landed))
  (with-cleanup (lambda () (call-kernel 'uncatch)) body))

(defun make-tag (b)                                     ; a new cons, which nothing else is eq to
  (allocate 8)
  (emit (sw s2 0 a5) (sw s2 4 a5) (addi a0 a5 0))
  (start-var (blk-var b))
  (load-var 'a0 (blk-var b)))

(define-generator block (node where)
  (with-slots
    (let* ((b (cadr node)) (end (gensym)) (inner (not-tail where)))
      (setf (blk-label b) (cons end inner))
      (setf (blk-slot b) *cleanups*)
      (cond ((blk-escapes b)
             (when (eq inner 'effect) (setq inner 'multi) (setf (blk-label b) (cons end inner)))
             (make-tag b)
             (with-catch end (lambda () (generate (caddr node) inner)))
             (emit-label end)
             (finish-multi where))
            (t (setf (blk-label b) (cons end where))
               (generate (caddr node) where)
               (emit-label end))))))

(define-generator return (node where)
  (let ((b (cadr node)))
    (cond ((not (eq (blk-fn b) *fn*))
           (generate (caddr node) 'multi)
           (load-var 'a4 (blk-var b))
           (call-kernel 'throw))
          (t (let ((end (car (blk-label b))) (how (cdr (blk-label b))))
               (if (eq *cleanups* (blk-slot b))
                   (generate (caddr node) how)
                   (progn (generate (caddr node) (not-tail how))
                          (leave-to (blk-slot b))
                          (finish-multi how)))
               (unless (eq how 'tail) (emit (j ,end))))))))

(define-generator tagbody (node where)
  (with-slots
    (let* ((b (cadr node)) (labels nil) (n 0) (parts (caddr node)))
      (dolist (p parts) (push (list (car p) (gensym) n) labels) (incf n))
      (setf (blk-label b) labels)
      (labels ((run () (dolist (p parts)
                         (when (car p) (emit-label (cadr (assoc (car p) labels))))
                         (dolist (x (cdr p)) (generate x 'effect)))))
        (cond ((blk-escapes b)
               (let ((s (new-slot)) (again (gensym)) (landed (gensym)) (end (gensym)))
                 (make-tag b)
                 (emit (li a0 1)) (save 'a0 s)
                 (emit-label again)
                 (load-var 'a0 (blk-var b))
                 (with-catch landed
                   (lambda ()
                     (setf (blk-slot b) *cleanups*)
                     (restore 'a0 s)
                     (dolist (l labels)
                       (when (car l) (emit (li a5 ,(+ 1 (* 2 (caddr l)))) (beq a0 a5 ,(cadr l)))))
                     (run)))
                 (emit (j ,end))
                 (emit-label landed) (save 'a0 s) (poll) (emit (j ,again))
                 (emit-label end)))
              (t (setf (blk-slot b) *cleanups*) (run))))
      (generate '(const nil) where))))

(define-generator go (node where)
  (let* ((b (cadr node)) (l (assoc (caddr node) (blk-label b))))
    (cond ((eq (blk-fn b) *fn*) (leave-to (blk-slot b)) (poll) (emit (j ,(cadr l))))
          (t (emit (li a0 ,(+ 1 (* 2 (caddr l)))) (li a7 1))
             (load-var 'a4 (blk-var b))
             (call-kernel 'throw)))))

(define-generator catch (node where)
  (let ((end (gensym)))
    (generate (cadr node) 'value)
    (with-catch end (lambda () (generate (caddr node) 'multi)))
    (emit-label end)
    (finish-multi where)))

;;; Values that have to be kept while something else runs. Only the first four are.

(defun keeping-values (body)
  (with-slots
    (let ((slots (list (new-slot) (new-slot) (new-slot) (new-slot))) (count (new-slot)) (r '(a0 a1 a2 a3)))
      (labels ((each (f) (mapcar f r slots)))
        (each (lambda (r s) (save r s)))
        (emit (slli a5 a7 1) (addi a5 a5 1)) (save 'a5 count)
        (funcall body)
        (each (lambda (r s) (restore r s)))
        (restore 'a7 count) (emit (srai a7 a7 1))))))

(define-generator values-prog1 (node where)
  (generate (cadr node) (not-tail where))
  (if (eq where 'effect) (generate (caddr node) 'effect)
      (keeping-values (lambda () (generate (caddr node) 'effect))))
  (finish-multi where))

(define-generator unwind-protect (node where)           ; the clean up is made twice : for leaving, and for being thrown past
  (let ((landed (gensym)) (end (gensym)) (after (caddr node)))
    (emit (li a0 10))                                   ; the unbound marker, which catches everything
    (call-kernel 'catch)
    (emit (bne t1 zero ,landed))
    (with-cleanup (lambda () (call-kernel 'uncatch) (keeping-values (lambda () (generate after 'effect))))
                  (lambda () (generate (cadr node) 'multi)))
    (emit (j ,end))
    (emit-label landed)
    (generate after 'effect)
    (call-kernel 'rethrow)
    (emit-label end)
    (finish-multi where)))

;;; multiple-value-call. One form's values are already where arguments go, when there are up to four.

(define-generator values-call (node where)
  (if (and (= (length node) 3))
      (with-slots
        (let ((s (new-slot)))
          (generate (cadr node) 'value) (save 'a0 s)
          (generate (caddr node) 'multi)
          (setq *out* (max *out* 16))                   ; the rest are moved from the thread to the stack
          (let ((many (gensym)) (go (gensym)) (next (gensym)))
            (emit (li a5 5) (bgeu a7 a5 ,many))
            (emit-label go)
            (emit (lw t0 (slot ,s) sp) (lw t1 0 t0) (jalr ra 0 t1))
            (later (emit-label many)
                   (emit (addi t0 a7 -4) (addi a5 s1 ,+thread-values+) (addi a6 sp 0))
                   (emit-label next)
                   (emit (lw t1 0 a5) (sw t1 0 a6) (addi a5 a5 4) (addi a6 a6 4) (addi t0 t0 -1)
                         (bne t0 zero ,next) (j ,go))))
          (finish-multi where)))
      (generate (list 'call 'apply (cadr node)
                      (let ((l '(const nil)))
                        (dolist (x (reverse (cddr node)) l)
                          (setq l (if (equal l '(const nil)) (list 'values-list x)
                                      (list 'call 'append (list 'values-list x) l))))))
                where)))

(define-generator values-list (node where)              ; a list of its values
  (generate (list 'values-call '(function list) (cadr node)) where))

;;; A whole function. fn-code becomes (instructions constants).

(defun generate-function (fn)
  (let ((*fn* fn) (*code* nil) (*late* nil) (*constants* nil) (*next* 0) (*most* 0) (*out* 0) (*cleanups* nil)
        (*errors* nil))
    (generate-start fn)
    (generate (fn-body fn) 'tail)
    (while *late* (funcall (pop *late*)))
    (setf (fn-code fn) (list (place-all (nreverse *code*)) *constants*))
    fn))

(defun generate-start (fn)
  (let* ((n (length (fn-required fn))) (most (+ n (length (fn-optional fn)))) (r '(a0 a1 a2 a3))
         (any (or (fn-rest fn) (fn-any-keys fn))) (bad (gensym)) (i 0) (rest nil)
         (vars (append (fn-required fn) (mapcar #'car (fn-optional fn)))) (passed nil) (count nil))
    (labels ((take (v)                                  ; argument i, into v's slot. Boxing comes after
               (let ((s (new-slot)))
                 (setf (var-slot v) s)
                 (if (< i 4) (save (nth i r) s) (progn (emit (lw a5 (over ,(- i 4)) sp)) (save 'a5 s)))
                 (incf i)))
             (box (v) (when (var-boxed v) (restore 'a0 (var-slot v)) (start-var v))))
      (cond ((and (= n most) (not any)) (if (= n 0) (emit (bne a7 zero ,bad)) (emit (li a5 ,n) (bne a7 a5 ,bad))))
            (t (when (> n 0) (emit (li a5 ,n) (bltu a7 a5 ,bad)))
               (unless any (emit (li a5 ,most) (bltu a5 a7 ,bad)))))
      (later (emit-label bad) (call-kernel 'arguments))
      (emit (enter))
      (dolist (v (fn-required fn)) (take v))
      ;; An optional argument that wasn't given must not leave what was in its register in the frame
      (when (or (fn-optional fn) any)
        (setq count (new-slot))
        (emit (slli a5 a7 1) (addi a5 a5 1)) (save 'a5 count))
      (dolist (o (fn-optional fn))
        (let ((l (gensym)))
          (emit (li a5 ,(+ i 1)) (bltu a7 a5 ,l)) (take (car o)) (emit-label l)))
      (when any
        (setq rest (new-slot))
        (emit (li t0 ,most) (addi t2 sp (over 0)))      ; the arguments after those, as a list in a0
        (call-kernel 'rest)
        (save 'a0 rest))
      (poll)
      (dolist (v (fn-required fn)) (box v))
      (setq i n)
      (dolist (o (fn-optional fn))
        (destructuring-bind (v default given) o
          (let ((has (gensym)) (hasnt (gensym)) (end (gensym)))
            (incf i)
            (restore 'a5 count) (emit (li a4 ,(+ 1 (* 2 i))) (bgeu a5 a4 ,has))
            (generate default 'value) (save 'a0 (var-slot v))
            (when given (load-constant 'a0 nil) (start-var given) (emit (j ,end)))
            (emit-label has)
            (when given
              (let ((*next* (var-slot given))) (load-constant 'a0 t) (start-var given))
              (emit-label end))
            (box v))))
      (when (fn-rest fn) (restore 'a0 rest) (start-var (fn-rest fn)))
      (when (and (fn-any-keys fn) (not (eq (fn-any-keys fn) 'all)))
        (restore 'a0 rest) (load-constant 'a1 (mapcar #'car (fn-keys fn)))
        (load-constant 't2 '%check-keys) (emit (lw t0 4 t2)) (emit-call 2 'value))
      (dolist (k (fn-keys fn))
        (destructuring-bind (key v default given) k
          (let ((has (gensym)) (end (gensym)) (slot (new-slot)) (flag (if given (new-slot) nil)))
            (restore 'a0 rest) (load-constant 'a1 key)  ; %find-key gives the list from the key on, or nil
            (load-constant 't2 '%find-key) (emit (lw t0 4 t2)) (emit-call 2 'value)
            (when given (save 'a0 flag))
            (emit (bne a0 s2 ,has))
            (generate default 'value) (emit (j ,end))
            (emit-label has) (emit (lw a0 4 a0) (lw a0 0 a0))
            (emit-label end)
            (setf (var-slot v) slot) (start-var v)
            (when given                                 ; T, not the list
              (let ((l (gensym)))
                (restore 'a0 flag) (emit (beq a0 s2 ,l)) (load-constant 'a0 t) (emit-label l))
              (setf (var-slot given) flag) (start-var given))))))))

;;; Now the frame's size is known : outgoing arguments, slots, s0 and ra, a multiple of 16.

(defun place-all (code)
  (let* ((out (* 4 *out*)) (slots (* 4 *most*)) (size (logand (+ out slots 8 15) -16)) (result nil))
    (labels ((offset (x)
               (cond ((atom x) x)
                     ((eq (car x) 'slot) (+ out (* 4 (cadr x))))
                     ((eq (car x) 'over) (+ size (* 4 (cadr x))))
                     ((eq (car x) 'constant) (+ 8 (* 4 (cadr x))))
                     (t (error "what offset is that" x))))
             (add (x) (push x result))
             (leave ()
               (add `(lw ra ,(- size 4) sp)) (add `(lw s0 ,(- size 8) sp)) (add `(addi sp sp ,size))))
      (dolist (x code)
        (cond ((symbolp x) (add x))
              ((eq (car x) 'enter)
               (add `(addi sp sp ,(- size))) (add `(sw ra ,(- size 4) sp)) (add `(sw s0 ,(- size 8) sp))
               (add '(addi s0 t0 0))
               (let ((at 0)) (while (< at (- size 8)) (add `(sw s2 ,at sp)) (incf at 4))))
              ((eq (car x) 'leave) (leave))
              ((eq (car x) 'return) (leave) (add '(jalr zero 0 ra)))
              (t (add (mapcar #'offset x)))))
      (nreverse result))))

(defun compile-form (name parameters body)              ; the fn, with all its code made
  (let ((*fn* nil)) (generate-function (analyse-function name parameters body nil))))

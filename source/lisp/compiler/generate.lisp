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

;;; The instructions so far, the last first.
(defvar *code* nil)

;;; Functions that make the parts that are seldom needed. They go after everything else, so that what is usual
;;; runs straight on.
(defvar *late* nil)

;;; The function's constants, in order.
(defvar *constants* nil)

;;; The next free slot of the frame.
(defvar *next* 0)

;;; The most slots that have been in use at once, which is how many the frame has.
(defvar *most* 0)

;;; How many words are needed at the bottom of the frame, for arguments that go on the stack.
(defvar *out* 0)

;;; What has to be undone to leave here, as functions that make the code for it, the innermost first.
(defvar *cleanups* nil)

;;; The error exits that there are already, as (kind . label), as a function needs each only once.
(defvar *errors* nil)

;;; Add instructions. A , puts in something that is worked out now.
;;;
;;;     instructions  as the assembler has them, not quoted
(defmacro emit (&rest instructions)
  `(progn ,@(mapcar (lambda (i) `(push ,(list 'quasiquote i) *code*)) instructions)))

;;; Put a label here.
;;;
;;;     l  a symbol, from gensym
(defun emit-label (l) (push l *code*))

;;; Put off making some code until the main part is done.
;;;
;;;     body  what makes it
(defmacro later (&rest body) `(push (lambda () ,@body) *late*))

;;; Take a slot of the frame.
;;;
;;;     Returns  its number
(defun new-slot ()
  (prog1 *next* (incf *next*) (when (> *next* *most*) (setq *most* *next*))))

;;; Give back, at the end of the body, the slots that it took.
;;;
;;;     body  what takes them
(defmacro with-slots (&rest body) `(let ((*next* *next*)) ,@body))

;;; Find a constant's place in the function's list, and add it if it isn't there.
;;;
;;;     c        the constant
;;;     Returns  its number, from 0
(defun constant-index (c)
  (or (position c *constants* :test #'same-constant)
      (progn (setq *constants* (append *constants* (list c))) (- (length *constants*) 1))))

;;; Can two constants be one ? Equal strings can, but not lists, as a program might change one.
;;;
;;;     a  a constant
;;;     b  another
(defun same-constant (a b)
  (or (eql a b) (and (stringp a) (stringp b) (string= a b))))

;;; The kernel. The order is the C's : source/components/kernel/include/kernel_module.h

;;; Where in the thread the lowest that sp may be is. It is made -1 to interrupt it.
(defconstant +thread-limit+ 0)

;;; Where in the thread the fifth value and the rest go.
(defconstant +thread-values+ 16)

;;; Where in the thread the table of the kernel's calls is.
(defconstant +thread-kernel+ 80)

(let ((n 0))
  (dolist (k '(allocate arguments poll catch uncatch throw rethrow bind unbind rest type-error unbound service apply applied))
    (setf (get k 'kernel) n) (incf n)))

;;; Call the kernel.
;;;
;;;     name  which call. The list of them above is in the same order as the C's
(defun call-kernel (name)
  (emit (lw t1 ,(+ +thread-kernel+ (* 4 (get name 'kernel))) s1) (jalr ra 0 t1)))

;;; Where to go when a register has the wrong type in it. The code there is made the first time that it is asked
;;; for.
;;;
;;;     kind     the type that it should have been
;;;     value    a0 or a1, the register
;;;     Returns  the label
(defun error-label (kind value)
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

;;; The word for a constant that isn't in memory.
;;;
;;;     c        the constant
;;;     Returns  the word for a fixnum or a character, or NIL for anything else
(defun immediate (c)
  (cond ((integerp c) (if (and (>= c -1073741824) (< c 1073741824)) (+ (* c 2) 1) nil))
        ((characterp c) (+ (* (char-code c) 256) 2))
        (t nil)))

;;; Load a constant from the function's list. A closure's constants are in the function that it was made from.
;;;
;;;     r  the register
;;;     c  the constant
(defun load-object (r c)
  (let ((k (constant-index c)))
    (if (fn-closed *fn*)
        (emit (lw a4 4 s0) (lw ,r (constant ,k) a4))
        (emit (lw ,r (constant ,k) s0)))))

;;; Load any constant, in the quickest way.
;;;
;;;     r  the register
;;;     c  the constant
(defun load-constant (r c)
  (cond ((null c) (emit (addi ,r s2 0)))
        ((immediate c) (emit (li ,r ,(immediate c))))
        (t (load-object r c))))

;;; Where in a closure a variable that it closes over is.
;;;
;;;     v  the var
(defun closed-offset (v) (+ 8 (* 4 (position v (fn-closed *fn*)))))

;;; Load what is in a variable's place : its value, or if it is boxed, its box.
;;;
;;;     r  the register
;;;     v  the var
(defun load-cell (r v)
  (if (eq (var-fn v) *fn*)
      (emit (lw ,r (slot ,(var-slot v)) sp))
      (emit (lw ,r ,(closed-offset v) s0))))

;;; Load a variable's value.
;;;
;;;     r  the register
;;;     v  the var
(defun load-var (r v)
  (load-cell r v)
  (when (var-boxed v) (emit (lw ,r 0 ,r))))

;;; Is a node a constant or a variable, which can be loaded into any register without disturbing the others ?
;;;
;;;     node  the node
(defun simple (node) (or (eq (car node) 'const) (eq (car node) 'local)))

;;; Is it simple, and nothing can change it while other arguments are worked out ?
;;;
;;;     node  the node
(defun steady (node)
  (or (eq (car node) 'const) (and (eq (car node) 'local) (not (var-assigned (cadr node))))))

;;; Load a simple node.
;;;
;;;     r     the register
;;;     node  the node
(defun load-simple (r node)
  (if (eq (car node) 'const) (load-constant r (cadr node)) (load-var r (cadr node))))

;;; Put a register in a slot.
;;;
;;;     r     the register
;;;     slot  the slot's number
(defun save (r slot) (emit (sw ,r (slot ,slot) sp)))

;;; Load a register from a slot.
;;;
;;;     r     the register
;;;     slot  the slot's number
(defun restore (r slot) (emit (lw ,r (slot ,slot) sp)))

;;; Is something true of every element of a list ? The compiler's own, as the library isn't there when it is first
;;; run.
;;;
;;;     f  the function to ask
;;;     l  the list
(defun every-one (f l) (dolist (x l t) (unless (funcall f x) (return nil))))

;;; Work out some nodes, and put them in the registers given, or on the stack when those run out.

;;; Work out some nodes, in order, and put them in registers, or on the stack when those run out. Simple ones are
;;; left until the end and loaded straight into place. The others are kept in slots, but for the last, which can
;;; stay in a0 until it is moved.
;;;
;;;     nodes      the nodes
;;;     registers  the registers to use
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

;;; Finish a node that has one value, which is in a0.
;;;
;;;     where  what is wanted of it
(defun finish (where)
  (case where
    (multi (emit (li a7 1)))
    (tail (emit (li a7 1)) (emit-return))))

;;; Return from the function. place-all turns it into instructions, when the frame's size is known.
(defun emit-return () (emit (return)))

;;; What to ask of a node when something has still to be done after it.
;;;
;;;     where    what is wanted of the whole
;;;     Returns  multi in place of tail
(defun not-tail (where) (if (eq where 'tail) 'multi where))

;;; Finish a node whose values, and how many, are where they should be.
;;;
;;;     where  what is wanted of it
(defun finish-multi (where) (when (eq where 'tail) (emit-return)))

;;; Make the code for a node.
;;;
;;;     node   the node
;;;     where  effect, value, multi or tail, as at the top of this file
(defun generate (node where)
  (funcall (or (get (car node) 'generator) (error "no generator for" (car node))) node where))

;;; Say how to make the code for a kind of node. It goes on the name's property list.
;;;
;;;     name   the kind
;;;     node   a name for the node
;;;     where  a name for what is wanted of it
;;;     body   makes the code
(defmacro define-generator (name (node where) &rest body)
  `(setf (get ',name 'generator) (lambda (,node ,where) ,@body)))

;;; (const value).
(define-generator const (node where)
  (unless (eq where 'effect) (load-constant 'a0 (cadr node)) (finish where)))

;;; (local var).
(define-generator local (node where)
  (unless (eq where 'effect) (load-var 'a0 (cadr node)) (finish where)))

;;; (global symbol) : a special variable, which might have no value.
(define-generator global (node where)
  (let ((l (gensym)) (s (cadr node)))
    (load-constant 'a0 s)
    (emit (lw a0 0 a0) (li a5 10) (beq a0 a5 ,l))
    (later (emit-label l) (load-constant 'a0 s) (call-kernel 'unbound))
    (finish where)))

;;; Storing in something that may be old marks its card : the byte at s5 + bits 10 to 23 of the address.
;;; For something new that is a card which has nothing to do with it, and does no harm.

;;; Mark the card of something that has been stored in, so that the next short collection looks there. a5 is used.
;;;
;;;     r  the register that has its address
(defun mark-card (r) (emit (slli a5 ,r 8) (srli a5 a5 18) (add a5 a5 s5) (sb zero 0 a5)))

;;; Store a value in an object, and mark its card.
;;;
;;;     value   the register that has the value
;;;     offset  how far into the object
;;;     base    the register that has its address
(defun emit-store (value offset base)
  (emit (sw ,value ,offset ,base))
  (mark-card base))

;;; (set-local var node).
(define-generator set-local (node where)
  (let ((v (cadr node)))
    (generate (caddr node) 'value)
    (cond ((var-boxed v) (load-cell 'a1 v) (emit-store 'a0 0 'a1))
          (t (save 'a0 (var-slot v))))
    (finish where)))

;;; (set-global symbol node).
(define-generator set-global (node where)
  (generate (caddr node) 'value)
  (load-constant 'a1 (cadr node))
  (emit-store 'a0 0 'a1)
  (finish where))

;;; (function symbol) : what is in its function slot. A symbol with none has a function called UNDEFINED there, which is looked for now, as
;;; whoever calls it later couldn't say which symbol it came from.
(define-generator function (node where)
  (let ((s (cadr node)) (l (gensym)))
    (load-constant 'a0 s)
    (load-constant 'a1 'undefined)
    (emit (lw a0 4 a0) (lw a5 4 a0) (beq a5 a1 ,l))
    (later (emit-label l) (load-constant 'a0 s) (load-constant 'a1 'function) (call-kernel 'type-error))
    (finish where)))

;;; (progn node ...) : all but the last are only for their effect.
(define-generator progn (node where)
  (let ((l (cdr node)))
    (while (cdr l) (generate (pop l) 'effect))
    (generate (car l) where)))

;;; Tests. They go to no when it is false, and otherwise carry on.

;;; Make the code for a test. It goes to a label if it is false, and otherwise carries on. Tests that the
;;; processor can do itself don't make a T or NIL first.
;;;
;;;     node  the test
;;;     no    the label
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

;;; (if test yes no).
(define-generator if (node where)
  (let ((no (gensym)) (end (gensym)))
    (generate-test (cadr node) no)
    (generate (caddr node) where)
    (unless (eq where 'tail) (emit (j ,end)))
    (emit-label no)
    (generate (cadddr node) where)
    (emit-label end)))

;;; Variables

;;; Make room for a new object. It is put at s3, which moves up, and the kernel is only called if that passes s4.
;;; a0 to a3 are kept, as they may have things in them for it.
;;;
;;;     size  how many bytes, a multiple of 8. a5 is left with the address
(defun allocate (size)
  (let ((slow (gensym)) (back (gensym)))
    (emit (addi a5 s3 0) (addi s3 s3 ,size) (bltu s4 s3 ,slow))
    (emit-label back)
    (later (emit-label slow) (emit (li t0 ,size)) (call-kernel 'allocate) (emit (j ,back)))))

;;; Give a variable its first value, which is in a0, and a box if it needs one.
;;;
;;;     v  the var. It gets a slot, if it hasn't one
(defun start-var (v)
  (when (var-boxed v)
    (allocate 8)
    (emit (sw a0 0 a5) (sw s2 4 a5) (addi a0 a5 0)))
  (unless (var-slot v) (setf (var-slot v) (new-slot)))
  (save 'a0 (var-slot v)))

;;; (let (var ...) (node ...) body).
(define-generator let (node where)
  (with-slots
    (let ((vars (cadr node)) (slots nil))
      (dolist (n (caddr node))
        (generate n 'value)
        (start-var (pop vars)))
      (generate (cadddr node) where))))

;;; Make some code that has something to undo at the end, or if it is left early.
;;;
;;;     cleanup  makes the code that undoes it
;;;     body     makes the code. Its values are left as for multi
(defun with-cleanup (cleanup body)
  (let ((*cleanups* (cons cleanup *cleanups*))) (funcall body))
  (funcall cleanup))

;;; (bind (symbol ...) (node ...) body) : special variables, which the kernel keeps the old values of.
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

;;; See if the thread has to stop, or the stack is full. Every function does as it starts, and every loop as it
;;; goes round.
(defun poll ()
  (let ((slow (gensym)) (back (gensym)))
    (emit (lw a5 ,+thread-limit+ s1) (bltu sp a5 ,slow))
    (emit-label back)
    (later (emit-label slow) (call-kernel 'poll) (emit (j ,back)))))

;;; Call the function that is in t0. In the last place, with no arguments on the stack, that is a jump, so a loop
;;; can be written as recursion.
;;;
;;;     n      how many arguments
;;;     where  what is wanted of its value
(defun emit-call (n where)
  (emit (li a7 ,n))
  (cond ((and (eq where 'tail) (<= n 4)) (emit (leave) (lw t1 0 t0) (jalr zero 0 t1)))
        (t (emit (lw t1 0 t0) (jalr ra 0 t1)) (finish-multi where))))

;;; (call symbol node ...). A folder may turn it into something simpler first.
(define-generator call (node where)
  (let* ((name (cadr node)) (nodes (cddr node)) (p (get name 'primitive)) (n (length nodes)))
    (cond ((get name 'folder)
           (let ((new (funcall (get name 'folder) node)))
             (if (equal new node) (generate-call name nodes n p where) (generate new where))))
          (t (generate-call name nodes n p where)))))

;;; Make the code for a call : the instructions of a primitive or a tester, if it is one with that many arguments,
;;; or a real call.
;;;
;;;     name   the function's symbol
;;;     nodes  the arguments
;;;     n      how many
;;;     p      the primitive, or NIL
;;;     where  what is wanted of it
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

;;; (funcall node node ...). If the function isn't known to be one, it is checked, and a symbol is changed for its
;;; function.
(define-generator funcall (node where)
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

;;; Make the function object for a fn, in a0. If it closes over nothing the constant itself will do. Otherwise it
;;; has the entry address, the function with the constants, and then what is closed over, which is NIL until fill-
;;; closure.
;;;
;;;     fn  the fn
(defun make-closure (fn)
  (load-constant 'a0 fn)
  (when (fn-closed fn)
    (let* ((slots (+ 2 (length (fn-closed fn)))) (n 8))
      (allocate (ash (ash (+ slots 2) -1) 3))
      (emit (li a4 ,(+ (* slots 256) 14)) (sw a4 0 a5) (addi a5 a5 4)
            (lw a4 0 a0) (sw a4 0 a5) (sw a0 4 a5) (addi a0 a5 0))
      (dolist (v (fn-closed fn)) (emit (sw s2 ,n a0)) (incf n 4))
      (when (= (logand slots 1) 0) (emit (sw s2 ,n a0))))))

;;; Put what is closed over in the closure in a0. Its card is marked, as it may have been moved among the old
;;; objects since it was made.
;;;
;;;     fn  the fn
(defun fill-closure (fn)
  (let ((n 8))
    (dolist (v (fn-closed fn))
      (load-cell 'a1 v)
      (emit (sw a1 ,n a0))
      (incf n 4))
    (when (fn-closed fn) (mark-card 'a0))))

;;; (lambda fn).
(define-generator lambda (node where)
  (generate-function (cadr node))
  (make-closure (cadr node))
  (fill-closure (cadr node))
  (finish where))

;;; (labels (var ...) (fn ...) body). Every closure is made before any is filled, as they can be closed over by
;;; each other.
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

;;; (while test body). Its value is NIL.
(define-generator while (node where)
  (let ((again (gensym)) (end (gensym)))
    (emit-label again)
    (generate-test (cadr node) end)
    (generate (caddr node) 'effect)
    (poll)
    (emit (j ,again))
    (emit-label end)
    (generate '(const nil) where)))

;;; Undo everything between here and somewhere further out.
;;;
;;;     cleanups  what *cleanups* was there
(defun leave-to (cleanups)
  (let ((l *cleanups*))
    (while (not (eq l cleanups))
      (let ((*cleanups* (cdr l))) (funcall (car l)))
      (setq l (cdr l)))))

;;; catch returns twice : with 0 in t1, and with 1 and the values when something is thrown to it.

;;; Make a catch. The kernel's catch returns twice : with 0 in t1, and with 1, and the values, when something is
;;; thrown to it.
;;;
;;;     landed  the label to go to the second time
;;;     body    makes the code that is inside it. The tag is in a0 when it starts
(defun with-catch (landed body)
  (call-kernel 'catch)
  (emit (bne t1 zero ,landed))
  (with-cleanup (lambda () (call-kernel 'uncatch)) body))

;;; Make a block's tag, in a0 and in its variable : a new cons, which nothing else is eq to.
;;;
;;;     b  the blk
(defun make-tag (b)
  (allocate 8)
  (emit (sw s2 0 a5) (sw s2 4 a5) (addi a0 a5 0))
  (start-var (blk-var b))
  (load-var 'a0 (blk-var b)))

;;; (block blk body). If nothing leaves it from another function it costs nothing. Otherwise it is a catch.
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

;;; (return blk node) : a jump, once what is between has been undone, or from another function a throw.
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

;;; (tagbody blk ((label node ...) ...)). If a go comes from another function, it is a catch in a loop : the
;;; number of the part to go to is thrown, and it starts again there.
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

;;; (go blk label) : a jump, or from another function a throw of the part's number.
(define-generator go (node where)
  (let* ((b (cadr node)) (l (assoc (caddr node) (blk-label b))))
    (cond ((eq (blk-fn b) *fn*) (leave-to (blk-slot b)) (poll) (emit (j ,(cadr l))))
          (t (emit (li a0 ,(+ 1 (* 2 (caddr l)))) (li a7 1))
             (load-var 'a4 (blk-var b))
             (call-kernel 'throw)))))

;;; (catch tag body).
(define-generator catch (node where)
  (let ((end (gensym)))
    (generate (cadr node) 'value)
    (with-catch end (lambda () (generate (caddr node) 'multi)))
    (emit-label end)
    (finish-multi where)))

;;; Values that have to be kept while something else runs. Only the first four are.

;;; Keep values, and how many there are, while something else runs. Only the first four are.
;;;
;;;     body  makes the code for it
(defun keeping-values (body)
  (with-slots
    (let ((slots (list (new-slot) (new-slot) (new-slot) (new-slot))) (count (new-slot)) (r '(a0 a1 a2 a3)))
      (labels ((each (f) (mapcar f r slots)))
        (each (lambda (r s) (save r s)))
        (emit (slli a5 a7 1) (addi a5 a5 1)) (save 'a5 count)
        (funcall body)
        (each (lambda (r s) (restore r s)))
        (restore 'a7 count) (emit (srai a7 a7 1))))))

;;; (values-prog1 node node) : the values of the first.
(define-generator values-prog1 (node where)
  (generate (cadr node) (not-tail where))
  (if (eq where 'effect) (generate (caddr node) 'effect)
      (keeping-values (lambda () (generate (caddr node) 'effect))))
  (finish-multi where))

;;; (unwind-protect node node). The clean up is made twice : for leaving in the ordinary way, and for being thrown
;;; past.
(define-generator unwind-protect (node where)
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

;;; (values-call function node ...). One form's values are already where arguments go, when there are up to four.
;;; More are moved from the thread to the stack. With several forms they are made into lists, for apply.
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

;;; (values-list node) : a list of its values.
(define-generator values-list (node where)
  (generate (list 'values-call '(function list) (cadr node)) where))

;;; A whole function. fn-code becomes (instructions constants).

;;; Make all the code for a fn. It has its own instructions, slots and constants, so this can be used while
;;; another is being made.
;;;
;;;     fn       the fn, whose code becomes (instructions constants)
;;;     Returns  the fn
(defun generate-function (fn)
  (let ((*fn* fn) (*code* nil) (*late* nil) (*constants* nil) (*next* 0) (*most* 0) (*out* 0) (*cleanups* nil)
        (*errors* nil))
    (generate-start fn)
    (generate (fn-body fn) 'tail)
    (while *late* (funcall (pop *late*)))
    (setf (fn-code fn) (list (place-all (nreverse *code*)) *constants*))
    fn))

;;; Make the start of a function : check how many arguments there are, put them in slots, and work out the
;;; optional and keyword ones. Inside it, take puts an argument in a variable's slot, and box gives it a box if it
;;; needs one. That comes later, as it may collect, and by then every argument has to be safe.
;;;
;;;     fn  the fn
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

;;; Finish a function's instructions, now that the frame's size is known. From the bottom it is the outgoing
;;; arguments, the slots, s0 and ra, and it is a multiple of 16. Every slot starts as NIL, so that the collector
;;; can always look at them.
;;;
;;;     code     the instructions, with slots and constants still by number
;;;     Returns  the real instructions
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

;;; Compile a function from its source.
;;;
;;;     name        its name, or NIL
;;;     parameters  its parameters
;;;     body        its forms
;;;     Returns     the fn, with all its code made
(defun compile-form (name parameters body)
  (let ((*fn* nil)) (generate-function (analyse-function name parameters body nil))))

;;; *******************************************************************************************
;;;
;;;     Name :      primitives.lisp
;;;     Purpose :   The functions that the compiler does itself, instead of calling them.
;;;     Date :      27th December 2026
;;;     Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
;;;
;;; *******************************************************************************************
;;;
;;;     Each still has to be a function too, for funcall : one that calls itself does, as in
;;;     (defun car (x) (car x)).

;;; Say how to compile a call of a function as instructions.
;;;
;;;     name       the function
;;;     arguments  the registers that its arguments are to be in. A call with another number of them is a real
;;;                call
;;;     body       makes the code, which leaves the value in a0
(defmacro define-primitive (name arguments &rest body)
  `(setf (get ',name 'primitive)
         (list ,(length arguments) (lambda (nodes) (generate-arguments nodes ',arguments) ,@body))))

;;; Say how to compile a function that is true or false. Used as a test, it never makes a T or NIL.
;;;
;;;     name       the function
;;;     arguments  the registers that its arguments are to be in
;;;     body       makes the code, which goes to the label no if it is false
(defmacro define-tester (name arguments &rest body)
  `(setf (get ',name 'tester)
         (list ,(length arguments) (lambda (nodes no) (generate-arguments nodes ',arguments) ,@body))))

;;; Give an error if a register hasn't a list in it. NIL is a cons in memory, so it will do.
;;;
;;;     r  the register
(defun check-cons (r)
  (let ((bad (error-label 'list r))) (emit (andi a5 ,r 7) (bne a5 zero ,bad))))

;;; A check, and a load.
(define-primitive car (a0) (check-cons 'a0) (emit (lw a0 0 a0)))

;;; A check, and a load.
(define-primitive cdr (a0) (check-cons 'a0) (emit (lw a0 4 a0)))

;;; Two words of new memory.
(define-primitive cons (a0 a1) (allocate 8) (emit (sw a0 0 a5) (sw a1 4 a5) (addi a0 a5 0)))

;;; Give an error if a register hasn't a cons in it, or has NIL, whose car mustn't be changed.
;;;
;;;     r  the register
(defun check-real-cons (r)
  (check-cons r)
  (let ((bad (error-label 'cons r))) (emit (beq ,r s2 ,bad))))

;;; The cons stays in a0, as that is what it returns.
(define-primitive rplaca (a0 a1) (check-real-cons 'a0) (emit-store 'a1 0 'a0))

;;; The same, for the second word.
(define-primitive rplacd (a0 a1) (check-real-cons 'a0) (emit-store 'a1 4 'a0))

;;; The same word.
(define-tester eq (a0 a1) (emit (bne a0 a1 ,no)))

;;; The bottom three bits are 0, and it isn't NIL.
(define-tester consp (a0) (emit (andi a5 a0 7) (bne a5 zero ,no) (beq a0 s2 ,no)))

;;; The bottom bit is 1. (A number of 31 bits, that isn't in memory.)
(define-tester %fixnump (a0) (emit (andi a5 a0 1) (beq a5 zero ,no)))

;;; The bottom byte is 2.
(define-tester characterp (a0) (emit (andi a5 a0 255) (addi a5 a5 -2) (bne a5 zero ,no)))

;;; The marker that a variable without a value has, 10.
(define-tester %unboundp (a0) (emit (addi a5 a0 -10) (bne a5 zero ,no)))

;;; Looking inside objects. These check nothing : the runtime does, before it uses them.

;;; The bottom three bits are 4 : anything in memory with a header.
(define-tester %objectp (a0) (emit (andi a5 a0 7) (addi a5 a5 -4) (bne a5 zero ,no)))

;;; An object's type, from its header, as a fixnum.
(define-primitive %type (a0) (emit (lbu a0 -4 a0) (srli a0 a0 3) (slli a0 a0 1) (addi a0 a0 1)))

;;; An object's length, from its header, as a fixnum.
(define-primitive %size (a0) (emit (lw a0 -4 a0) (srli a0 a0 8) (slli a0 a0 1) (addi a0 a0 1)))

;;; (%slot object n) : one word of an object. A fixnum is 2n + 1, so doubling it and taking 2 gives 4n.
(define-primitive %slot (a0 a1) (emit (slli a1 a1 1) (add a0 a0 a1) (lw a0 -2 a0)))

;;; (%set-slot object n value) : change one, and mark the card of the slot itself.
(define-primitive %set-slot (a0 a1 a2)
  (emit (slli a1 a1 1) (add a5 a0 a1) (sw a2 -2 a5))
  (mark-card 'a5)
  (emit (addi a0 a2 0)))

;;; (%service number a b c) : ask the kernel to do something. The numbers are in _KService(), and in api.md.
(define-primitive %service (a0 a1 a2 a3) (call-kernel 'service))

;;; (%byte object n) : one byte of a string or of bytes.
(define-primitive %byte (a0 a1) (emit (srai a1 a1 1) (add a0 a0 a1) (lbu a0 0 a0) (slli a0 a0 1) (addi a0 a0 1)))

;;; (%set-byte object n value). There is no card to mark, as a byte isn't a pointer.
(define-primitive %set-byte (a0 a1 a2)
  (emit (srai a1 a1 1) (add a0 a0 a1) (srai a5 a2 1) (sb a5 0 a0) (addi a0 a2 0)))

;;; A character's code, with no check.
(define-primitive %char-code (a0) (emit (srli a0 a0 8) (slli a0 a0 1) (addi a0 a0 1)))

;;; The character with a code, with no check.
(define-primitive %code-char (a0) (emit (srai a0 a0 1) (slli a0 a0 8) (addi a0 a0 2)))

;;; Half of a fixnum, rounded down.
(define-primitive %half (a0) (emit (srai a0 a0 1) (ori a0 a0 1)))

;;; (%throw tag value). throw itself is a function, so that it can be a value.
(define-analyser %throw (x scope) (cons 'throw (analyse-all (cdr x) scope)))

;;; (throw tag node). The kernel wants the tag in a4, and the values where they are returned.
(define-generator throw (node where)
  (with-slots
    (let ((s (new-slot)))
      (generate (cadr node) 'value) (save 'a0 s)
      (generate (caddr node) 'multi)
      (restore 'a4 s) (call-kernel 'throw))))

;;; (%apply function list) : call it with a list of arguments.
(define-analyser %apply (x scope) (cons 'apply (analyse-all (cdr x) scope)))

;;; (apply node node). The kernel puts the arguments where they go.
(define-generator apply (node where)
  (generate-arguments (cdr node) '(a0 a1))
  (call-kernel 'apply)
  (finish-multi where))

;;; For hash tables : a number from where something is, whether it is old, so not about to move, and how
;;; many collections there have been, of either kind

;;; A number made from where something is. It changes when the thing is moved.
(define-primitive %address (a0) (emit (ori a0 a0 1)))

;;; Is it among the old objects, whose addresses start with 73, and so not about to move ?
(define-tester %oldp (a0) (emit (srli a5 a0 24) (addi a5 a5 -73) (bne a5 zero ,no)))

;;; How many short collections there have been.
(define-primitive %collections () (emit (lw a0 8 s1)))

;;; How many full collections there have been.
(define-primitive %full-collections () (emit (lw a0 12 s1)))

;;; (%hold n) : 1 to keep other threads from running, or 0 to let them. It returns what it was, and is only two instructions, so
;;; the hash tables can afford it.
(define-primitive %hold (a0) (emit (lw a5 160 s1) (sw a0 160 s1) (addi a0 a5 0)))

;;; Arithmetic. Both being fixnums is done here, and anything else, or a result that won't fit, is
;;; done by a function.

;;; Make a call to be used when the quick way won't do. It goes after everything else, and a0 and a1 must still be
;;; as they were.
;;;
;;;     name     the function to call
;;;     back     the label to go back to, with its value in a0
;;;     Returns  the label that starts it
(defun slow-call (name back)
  (let ((l (gensym)))
    (later (emit-label l) (load-constant 't2 name) (emit (lw t0 4 t2)) (emit-call 2 'value) (emit (j ,back)))
    l))

;;; Is a node a number that will go in an instruction, once it is doubled ?
;;;
;;;     node  the node
(defun small-constant (node)
  (and (eq (car node) 'const) (integerp (cadr node)) (fits (* 2 (cadr node)) 11)))

;;; Go to a label unless a0 and a1 are both fixnums.
;;;
;;;     slow  the label
(defun check-fixnums (slow) (emit (and a5 a0 a1) (andi a5 a5 1) (beq a5 zero ,slow)))

;;; Make the code for + or -. An answer that is too big for a fixnum shows by its sign, and the slow way does
;;; that, and anything that isn't a fixnum.
;;;
;;;     nodes      the two arguments
;;;     n          a constant to add to the first, or NIL if both are to be in registers
;;;     slow-name  %add or %subtract, which also says which it is. It isn't used if n is given
(defun generate-add (nodes n slow-name)
  (let* ((back (gensym)) (slow (gensym)))
    (generate-arguments (if n (list (car nodes)) nodes) '(a0 a1))
    (cond (n (emit (andi a5 a0 1) (beq a5 zero ,slow) (addi a5 a0 ,(* 2 n)))
             (if (< n 0) (emit (blt a0 a5 ,slow)) (emit (blt a5 a0 ,slow)))
             (later (emit-label slow) (load-constant 'a1 n) (load-constant 't2 '%add) (emit (lw t0 4 t2))
                    (emit-call 2 'value) (emit (j ,back))))
          (t (check-fixnums slow)
             (if (eq slow-name '%add)
                 (emit (addi a5 a0 -1) (add a5 a5 a1) (xor t0 a5 a0) (xor t1 a5 a1))
                 (emit (sub a5 a0 a1) (addi a5 a5 1) (xor t0 a5 a0) (xor t1 a0 a1)))
             (emit (and t0 t0 t1) (blt t0 zero ,slow))
             (later (emit-label slow) (load-constant 't2 slow-name) (emit (lw t0 4 t2)) (emit-call 2 'value)
                    (emit (j ,back)))))
    (emit (addi a0 a5 0))
    (emit-label back)))

(setf (get '+ 'primitive)
      (list 2 (lambda (nodes)
                (cond ((small-constant (cadr nodes)) (generate-add nodes (cadr (cadr nodes)) nil))
                      ((small-constant (car nodes)) (generate-add (cdr nodes) (cadr (car nodes)) nil))
                      (t (generate-add nodes nil '%add))))))
(setf (get '- 'primitive)
      (list 2 (lambda (nodes)
                (if (small-constant (cadr nodes))
                    (generate-add nodes (- (cadr (cadr nodes))) nil)
                    (generate-add nodes nil '%subtract)))))

;;; Multiply, and see that the top half is only the sign of the bottom.
(define-primitive * (a0 a1)
  (let* ((back (gensym)) (slow (slow-call '%multiply back)))
    (check-fixnums slow)
    (emit (srai t0 a0 1) (addi t1 a1 -1) (mul a5 t0 t1) (mulh t0 t0 t1) (srai t1 a5 31) (bne t0 t1 ,slow)
          (addi a0 a5 1))
    (emit-label back)))

;;; Make a primitive that works on the bits of two whole numbers.
;;;
;;;     name          the function
;;;     slow-name     what does it if they aren't both fixnums
;;;     instructions  what does it if they are
(defmacro define-logical (name slow-name &rest instructions)
  `(define-primitive ,name (a0 a1)
     (let* ((back (gensym)) (slow (slow-call ',slow-name back)))
       (check-fixnums slow)
       (emit ,@instructions)
       (emit-label back))))

;;; The bottom bits, which are 1, stay 1.
(define-logical logand %logand (and a0 a0 a1))

;;; The same.
(define-logical logior %logior (or a0 a0 a1))

;;; The bottom bits cancel out, so 1 is added.
(define-logical logxor %logxor (xor a0 a0 a1) (addi a0 a0 1))

;;; Make a tester that compares two numbers. Fixnums compare as their words do.
;;;
;;;     name       the function
;;;     slow-name  what does it if they aren't both fixnums
;;;     branch     the branch to take when it is false
(defmacro define-comparison (name slow-name branch)
  `(define-tester ,name (a0 a1)
     (let ((slow (gensym)) (yes (gensym)))
       (check-fixnums slow)
       (emit (,@branch ,(list 'unquote 'no)))
       (emit-label yes)
       (later (emit-label slow) (load-constant 't2 ',slow-name) (emit (lw t0 4 t2)) (emit-call 2 'value)
              (emit (beq a0 s2 ,(list 'unquote 'no)) (j ,(list 'unquote 'yes)))))))

;;; False if they aren't equal.
(define-comparison = %same-number (bne a0 a1))

;;; False if they are equal.
(define-comparison /= %different-number (beq a0 a1))

;;; False if a is b or more.
(define-comparison < %less (bge a0 a1))

;;; False if b is a or more.
(define-comparison > %greater (bge a1 a0))

;;; False if b is less than a.
(define-comparison <= %not-greater (blt a1 a0))

;;; False if a is less than b.
(define-comparison >= %not-less (blt a0 a1))

;;; Calls that become others

;;; Say how a call can be turned into another that is simpler, before any code is made for it.
;;;
;;;     name  the function
;;;     node  a name for the call node
;;;     body  returns another node, or the same one if it can't be
(defmacro define-folder (name (node) &rest body) `(setf (get ',name 'folder) (lambda (,node) ,@body)))

;;; Turn a call with many arguments into calls with two : (+ a b c) to (+ (+ a b) c).
;;;
;;;     node     the call
;;;     nothing  what it is with no arguments
;;;     Returns  the new node
(defun fold-pairs (node nothing)
  (let ((n (length (cddr node))))
    (cond ((= n 0) (list 'const nothing))
          ((> n 2) (let ((r (list 'call (cadr node) (caddr node) (cadddr node))))
                     (dolist (x (cddr (cddr node)) r) (setq r (list 'call (cadr node) r x)))))
          (t node))))

;;; Two at a time.
(define-folder + (node) (fold-pairs node 0))

;;; Two at a time.
(define-folder * (node) (fold-pairs node 1))

;;; Two at a time.
(define-folder logand (node) (fold-pairs node -1))

;;; Two at a time.
(define-folder logior (node) (fold-pairs node 0))

;;; Two at a time.
(define-folder logxor (node) (fold-pairs node 0))

;;; (- a) is (- 0 a), and more than two arguments are taken off one at a time.
(define-folder - (node)
  (cond ((= (length node) 3) (list 'call '- '(const 0) (caddr node)))
        ((> (length node) 4) (fold-pairs node 0))
        (t node)))

;;; Is a node a constant that eql finds just as well with eq, which is one instruction ?
;;;
;;;     node  the node
(defun is-eq-constant (node)
  (and (eq (car node) 'const) (or (symbolp (cadr node)) (immediate (cadr node)))))

;;; eq will do if either is such a constant, as it usually is in a case.
(define-folder eql (node)
  (if (and (= (length node) 4) (or (is-eq-constant (caddr node)) (is-eq-constant (cadddr node))))
      (list* 'call 'eq (cddr node)) node))

;;; An addition.
(define-folder 1+ (node) (list 'call '+ (caddr node) '(const 1)))

;;; A subtraction.
(define-folder 1- (node) (list 'call '- (caddr node) '(const 1)))

;;; A comparison.
(define-folder zerop (node) (list 'call '= (caddr node) '(const 0)))
(dolist (f '((first car) (rest cdr) (cadr car cdr) (second car cdr) (cddr cdr cdr) (caar car car) (cdar cdr car)
             (caddr car cdr cdr) (third car cdr cdr) (cdddr cdr cdr cdr) (cadddr car cdr cdr cdr)))
  (let ((path (cdr f)))
    (setf (get (car f) 'folder)
          (lambda (node)
            (if (= (length node) 3)
                (let ((x (caddr node))) (dolist (p (reverse path) x) (setq x (list 'call p x))))
                node)))))

(setf (get 'not 'primitive)
      (list 1 (lambda (nodes) (generate (list 'if (car nodes) '(const nil) '(const t)) 'value))))
(setf (get 'null 'primitive) (get 'not 'primitive))

;;; values : up to four in registers, and the rest in the thread

;;; (values x) is x with only one value, which going through a variable makes sure of.

;;; (values node ...), up to four, which go in registers. If only one is wanted, the others are still worked out.
(define-generator values (node where)
  (let ((nodes (cdr node)) (n (length (cdr node))))
    (cond ((= n 0) (load-constant 'a0 nil))
          ((or (eq where 'value) (eq where 'effect))
           (generate (car nodes) 'value)
           (when (cdr nodes)
             (with-slots
               (let ((s (new-slot)))
                 (save 'a0 s)
                 (dolist (x (cdr nodes)) (generate x 'effect))
                 (restore 'a0 s)))))
          ((<= n 4) (generate-arguments nodes '(a0 a1 a2 a3)))
          (t (error "more than four values isn't done yet")))
    (unless (or (eq where 'value) (eq where 'effect)) (emit (li a7 ,n)))
    (finish-multi where)))

;;; (values form ...). (values x) is x with only one of its values, which going through a variable makes sure of.
(define-analyser values (x scope)
  (if (= (length x) 2)
      (let ((v (new-var 'one))) (list 'let (list v) (list (analyse (cadr x) scope)) (list 'local v)))
      (cons 'values (analyse-all (cdr x) scope))))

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

(defmacro define-primitive (name arguments &rest body)  ; the arguments are in a0, a1 ..., and the value goes in a0
  `(setf (get ',name 'primitive)
         (list ,(length arguments) (lambda (nodes) (generate-arguments nodes ',arguments) ,@body))))

(defmacro define-tester (name arguments &rest body)     ; goes to no if it is false
  `(setf (get ',name 'tester)
         (list ,(length arguments) (lambda (nodes no) (generate-arguments nodes ',arguments) ,@body))))

(defun check-cons (r)
  (let ((bad (error-label 'list r))) (emit (andi a5 ,r 7) (bne a5 zero ,bad))))

(define-primitive car (a0) (check-cons 'a0) (emit (lw a0 0 a0)))
(define-primitive cdr (a0) (check-cons 'a0) (emit (lw a0 4 a0)))
(define-primitive cons (a0 a1) (allocate 8) (emit (sw a0 0 a5) (sw a1 4 a5) (addi a0 a5 0)))

(defun check-real-cons (r)                              ; NIL's car mustn't be changed
  (check-cons r)
  (let ((bad (error-label 'cons r))) (emit (beq ,r s2 ,bad))))

(define-primitive rplaca (a0 a1) (check-real-cons 'a0) (emit-store 'a1 0 'a0))
(define-primitive rplacd (a0 a1) (check-real-cons 'a0) (emit-store 'a1 4 'a0))

(define-tester eq (a0 a1) (emit (bne a0 a1 ,no)))
(define-tester consp (a0) (emit (andi a5 a0 7) (bne a5 zero ,no) (beq a0 s2 ,no)))
(define-tester %fixnump (a0) (emit (andi a5 a0 1) (beq a5 zero ,no)))
(define-tester characterp (a0) (emit (andi a5 a0 255) (addi a5 a5 -2) (bne a5 zero ,no)))
(define-tester %unboundp (a0) (emit (addi a5 a0 -10) (bne a5 zero ,no)))

;;; Looking inside objects. These check nothing : the runtime does, before it uses them.

(define-tester %objectp (a0) (emit (andi a5 a0 7) (addi a5 a5 -4) (bne a5 zero ,no)))
(define-primitive %type (a0) (emit (lbu a0 -4 a0) (srli a0 a0 3) (slli a0 a0 1) (addi a0 a0 1)))
(define-primitive %size (a0) (emit (lw a0 -4 a0) (srli a0 a0 8) (slli a0 a0 1) (addi a0 a0 1)))
(define-primitive %slot (a0 a1) (emit (slli a1 a1 1) (add a0 a0 a1) (lw a0 -2 a0)))
(define-primitive %set-slot (a0 a1 a2)
  (emit (slli a1 a1 1) (add a5 a0 a1) (sw a2 -2 a5))
  (mark-card 'a5)
  (emit (addi a0 a2 0)))
(define-primitive %service (a0 a1 a2 a3) (call-kernel 'service))  ; the C kernel's : see _KService
(define-primitive %byte (a0 a1) (emit (srai a1 a1 1) (add a0 a0 a1) (lbu a0 0 a0) (slli a0 a0 1) (addi a0 a0 1)))
(define-primitive %set-byte (a0 a1 a2)
  (emit (srai a1 a1 1) (add a0 a0 a1) (srai a5 a2 1) (sb a5 0 a0) (addi a0 a2 0)))
(define-primitive %char-code (a0) (emit (srli a0 a0 8) (slli a0 a0 1) (addi a0 a0 1)))
(define-primitive %code-char (a0) (emit (srai a0 a0 1) (slli a0 a0 8) (addi a0 a0 2)))

(define-primitive %half (a0) (emit (srai a0 a0 1) (ori a0 a0 1)))   ; of a fixnum, rounded down

(define-analyser %throw (x scope) (cons 'throw (analyse-all (cdr x) scope)))
(define-generator throw (node where)
  (with-slots
    (let ((s (new-slot)))
      (generate (cadr node) 'value) (save 'a0 s)
      (generate (caddr node) 'multi)
      (restore 'a4 s) (call-kernel 'throw))))

(define-analyser %apply (x scope) (cons 'apply (analyse-all (cdr x) scope)))
(define-generator apply (node where)
  (generate-arguments (cdr node) '(a0 a1))
  (call-kernel 'apply)
  (finish-multi where))

;;; For hash tables : a number from where something is, whether it is old, so not about to move, and how
;;; many collections there have been, of either kind

(define-primitive %address (a0) (emit (ori a0 a0 1)))
(define-tester %oldp (a0) (emit (srli a5 a0 24) (addi a5 a5 -73) (bne a5 zero ,no)))
(define-primitive %collections () (emit (lw a0 8 s1)))
(define-primitive %full-collections () (emit (lw a0 12 s1)))

;;; Arithmetic. Both being fixnums is done here, and anything else, or a result that won't fit, is
;;; done by a function.

(defun slow-call (name back)                            ; to be done later. a0 and a1 are still as they were
  (let ((l (gensym)))
    (later (emit-label l) (load-constant 't2 name) (emit (lw t0 4 t2)) (emit-call 2 'value) (emit (j ,back)))
    l))

(defun small-constant (node)                            ; a number that will go in an instruction, doubled
  (and (eq (car node) 'const) (integerp (cadr node)) (fits (* 2 (cadr node)) 11)))

(defun check-fixnums (slow) (emit (and a5 a0 a1) (andi a5 a5 1) (beq a5 zero ,slow)))

(defun generate-add (nodes n slow-name)                 ; n is a constant to add, or nil if both are in registers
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

(define-primitive * (a0 a1)
  (let* ((back (gensym)) (slow (slow-call '%multiply back)))
    (check-fixnums slow)
    (emit (srai t0 a0 1) (addi t1 a1 -1) (mul a5 t0 t1) (mulh t0 t0 t1) (srai t1 a5 31) (bne t0 t1 ,slow)
          (addi a0 a5 1))
    (emit-label back)))

(defmacro define-logical (name slow-name &rest instructions)
  `(define-primitive ,name (a0 a1)
     (let* ((back (gensym)) (slow (slow-call ',slow-name back)))
       (check-fixnums slow)
       (emit ,@instructions)
       (emit-label back))))
(define-logical logand %logand (and a0 a0 a1))
(define-logical logior %logior (or a0 a0 a1))
(define-logical logxor %logxor (xor a0 a0 a1) (addi a0 a0 1))

(defmacro define-comparison (name slow-name branch)     ; branch goes when it is false
  `(define-tester ,name (a0 a1)
     (let ((slow (gensym)) (yes (gensym)))
       (check-fixnums slow)
       (emit (,@branch ,(list 'unquote 'no)))
       (emit-label yes)
       (later (emit-label slow) (load-constant 't2 ',slow-name) (emit (lw t0 4 t2)) (emit-call 2 'value)
              (emit (beq a0 s2 ,(list 'unquote 'no)) (j ,(list 'unquote 'yes)))))))
(define-comparison = %same-number (bne a0 a1))
(define-comparison /= %different-number (beq a0 a1))
(define-comparison < %less (bge a0 a1))
(define-comparison > %greater (bge a1 a0))
(define-comparison <= %not-greater (blt a1 a0))
(define-comparison >= %not-less (blt a0 a1))

;;; Calls that become others

(defmacro define-folder (name (node) &rest body) `(setf (get ',name 'folder) (lambda (,node) ,@body)))

(defun fold-pairs (node nothing)                        ; (+ a b c) to (+ (+ a b) c)
  (let ((n (length (cddr node))))
    (cond ((= n 0) (list 'const nothing))
          ((> n 2) (let ((r (list 'call (cadr node) (caddr node) (cadddr node))))
                     (dolist (x (cddr (cddr node)) r) (setq r (list 'call (cadr node) r x)))))
          (t node))))
(define-folder + (node) (fold-pairs node 0))
(define-folder * (node) (fold-pairs node 1))
(define-folder logand (node) (fold-pairs node -1))
(define-folder logior (node) (fold-pairs node 0))
(define-folder logxor (node) (fold-pairs node 0))
(define-folder - (node)
  (cond ((= (length node) 3) (list 'call '- '(const 0) (caddr node)))
        ((> (length node) 4) (fold-pairs node 0))
        (t node)))

(defun is-eq-constant (node)                            ; something that eql finds as well with eq
  (and (eq (car node) 'const) (or (symbolp (cadr node)) (immediate (cadr node)))))
(define-folder eql (node)
  (if (and (= (length node) 4) (or (is-eq-constant (caddr node)) (is-eq-constant (cadddr node))))
      (list* 'call 'eq (cddr node)) node))

(define-folder 1+ (node) (list 'call '+ (caddr node) '(const 1)))
(define-folder 1- (node) (list 'call '- (caddr node) '(const 1)))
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

(define-analyser values (x scope)
  (if (= (length x) 2)
      (let ((v (new-var 'one))) (list 'let (list v) (list (analyse (cadr x) scope)) (list 'local v)))
      (cons 'values (analyse-all (cdr x) scope))))

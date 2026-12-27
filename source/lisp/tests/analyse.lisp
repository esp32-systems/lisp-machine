;;; *******************************************************************************************
;;;
;;;     Name :      analyse.lisp
;;;     Purpose :   Tests of the compiler's first half. base.lisp is loaded first, for check.
;;;     Date :      27th December 2026
;;;     Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
;;;
;;; *******************************************************************************************

(defun tree (x) (describe-node (analyse-function 'test nil (list x) nil)))
(defun tree-body (x) (car (last (tree x))))

(check (tree-body '(let ((x 1)) (setq x 2) x)) (let (x) ((const 1)) (progn (set-local x (const 2)) (local x))))
(check (tree-body '(let ((x 1)) (lambda () x))) (let (x) ((const 1)) (lambda (fn nil nil nil nil closes (x) (local x)))))
(check (tree-body '(let ((x 1)) (lambda () (setq x 2))))
       (let (boxed-x) ((const 1)) (lambda (fn nil nil nil nil closes (boxed-x) (set-local boxed-x (const 2))))))
;; The function in the middle doesn't use x, but has to be given it to pass on
(check (tree-body '(let ((x 1)) (lambda () (lambda () x))))
       (let (x) ((const 1)) (lambda (fn nil nil nil nil closes (x) (lambda (fn nil nil nil nil closes (x) (local x)))))))
(check (tree-body '(block a (return-from a 1))) (block (blk a stays) (return (blk a stays) (const 1))))
(check (tree-body '(block a (lambda () (return-from a 1))))
       (block (blk a escapes) (lambda (fn nil nil nil nil closes (a) (return (blk a escapes) (const 1))))))
(check (tree-body '(let ((*special* 2) (y 3)) (f *special* y)))
       (let (*special* y) ((const 2) (const 3)) (bind (*special*) ((local *special*)) (call f (global *special*) (local y)))))
(check (tree-body '(labels ((f (n) (f n))) (f 1)))
       (labels (f) ((fn (n) nil nil nil closes (f) (block (blk f stays) (funcall (local f) (local n))))) (funcall (local f) (const 1))))
(check (tree-body '(tagbody a (g) (go a))) (tagbody (blk nil stays) ((nil) (a (call g) (go (blk nil stays) a)))))
(check (tree-body '(if t 1 2)) (const 1))
(check (tree-body '`(a ,b)) (call cons (const a) (call cons (global b) (const nil))))
(check (car (tree-body '(when x y))) if)
(check (tree-body '(lambda (a &optional (b a c) &key d))) 
       (lambda (fn (a) ((b (local a) c)) nil ((:d d (const nil) nil)) closes nil (const nil))))

(princ *tests*) (princ " tests, ") (princ *failures*) (princ " wrong") (terpri)
(when (> *failures* 0) (error "tests failed"))

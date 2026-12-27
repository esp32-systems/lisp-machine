;;; *******************************************************************************************
;;;
;;;     Name :      base.lisp
;;;     Purpose :   Tests of the language, for the bootstrap's Lisp and for the machine's own.
;;;     Date :      27th December 2026
;;;     Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
;;;
;;; *******************************************************************************************

(defvar *tests* 0)
(defvar *failures* 0)

(defmacro check (form expected)
  (let ((v (gensym)))
    `(let ((,v ,form))
       (setq *tests* (+ *tests* 1))
       (unless (equal ,v ',expected)
         (setq *failures* (+ *failures* 1))
         (princ "wrong : ") (print ',form) (princ "   gave ") (print ,v)))))

(check (let ((x 1) (y 2)) (let ((x y) (y x)) (list x y))) (2 1))
(check (let* ((x 1) (y (+ x 1))) (list x y)) (1 2))
(check `(1 ,(+ 1 1) ,@(list 3 4) 5 . 6) (1 2 3 4 5 . 6))
(check (labels ((f (n) (if (= n 0) 1 (* n (f (- n 1)))))) (f 25)) 15511210043330985984000000)
(check (block a (block b (return-from a 1)) 2) 1)
(check (funcall (block a (lambda () 3))) 3)
(check (let ((i 0)) (tagbody again (setq i (+ i 1)) (if (< i 5) (go again))) i) 5)
(check (catch 'x (unwind-protect (throw 'x 1) 2)) 1)
(check (let ((r nil)) (catch 'x (unwind-protect (throw 'x 1) (push 'done r))) r) (done))
(check (multiple-value-bind (q r) (floor -7 2) (list q r)) (-4 1))
(check (multiple-value-bind (q r) (truncate -7 2) (list q r)) (-3 -1))
(check (multiple-value-bind (a b) 1 (list a b)) (1 nil))
(check (funcall (lambda (a &optional (b (+ a 1) c) &rest d) (list a b c d)) 1) (1 2 nil nil))
(check (funcall (lambda (a &optional (b 2 c) &rest d) (list a b c d)) 1 5 6 7) (1 5 t (6 7)))
(check (funcall (lambda (&key a (b 9 c)) (list a b c)) :a 1) (1 9 nil))
(check (funcall (lambda (&key a (b 9 c)) (list a b c)) :b 1 :a 2) (2 1 t))
(check (destructuring-bind ((a b) &rest c) '((1 2) 3 4) (list a b c)) (1 2 (3 4)))
(check (let ((fs (mapcar (lambda (x) (lambda () (setq x (+ x 1)))) '(1 2)))) (funcall (car fs)) (list (funcall (car fs)) (funcall (cadr fs)))) (3 3))
(check (case 3 (1 'a) ((2 3) 'b) (t 'c)) b)
(check (cond (nil 1) ((assoc 2 '((1 . a) (2 . b)))) (t 3)) (2 . b))
(check (dotimes (i 5 i)) 5)
(check (dolist (x '(1 2 3)) (when (= x 2) (return x))) 2)
(check (let ((h (make-hash-table :test 'equal))) (setf (gethash "a" h) 1) (list (gethash "a" h) (gethash "b" h 7))) (1 7))
(check (let ((l (list 1 2 3))) (incf (cadr l) 5) (push 0 (cdr l)) (list (pop l) l)) (1 (0 7 3)))
(check (append '(1) nil '(2 3) '(4 . 5)) (1 2 3 4 . 5))
(check (mapcar #'+ '(1 2 3) '(10 20)) (11 22))
(check (ash -5 -1) -3)
(check (logand -1 255) 255)
(defvar *special* 1)
(defun read-special () *special*)
(check (list (let ((*special* 2)) (read-special)) (read-special)) (2 1))
(check (char-code #\Space) 32)
(check (member 'c '(a b c d)) (c d))
(check (reverse '(1 2 3)) (3 2 1))

(princ *tests*) (princ " tests, ") (princ *failures*) (princ " wrong") (terpri)
(when (> *failures* 0) (error "tests failed"))

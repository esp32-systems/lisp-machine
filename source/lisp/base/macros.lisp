;;; *******************************************************************************************
;;;
;;;     Name :      macros.lisp
;;;     Purpose :   The standard macros, and the list functions that they and the compiler need.
;;;     Date :      27th December 2026
;;;     Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
;;;
;;; *******************************************************************************************
;;;
;;;     Used by the bootstrap's Lisp and by the machine's own, so it uses only what both have.
;;;

(defun not (x) (if x nil t))
(defun null (x) (if x nil t))
(defun atom (x) (if (consp x) nil t))
(defun listp (x) (if x (consp x) t))
(defun caar (x) (car (car x)))
(defun cadr (x) (car (cdr x)))
(defun cdar (x) (cdr (car x)))
(defun cddr (x) (cdr (cdr x)))
(defun cadar (x) (car (cdr (car x))))
(defun caddr (x) (car (cdr (cdr x))))
(defun cdddr (x) (cdr (cdr (cdr x))))
(defun cadddr (x) (car (cdr (cdr (cdr x)))))
(defun first (x) (car x))
(defun second (x) (cadr x))
(defun third (x) (caddr x))
(defun fourth (x) (cadddr x))
(defun rest (x) (cdr x))
(defun list* (first &rest others)
  (if others (cons first (apply #'list* others)) first))

(defmacro when (test &rest body) (list 'if test (cons 'progn body)))
(defmacro unless (test &rest body) (list 'if test nil (cons 'progn body)))
(defmacro return (&optional value) (list 'return-from nil value))

(defmacro while (test &rest body)
  (list 'block nil (list* '%while test body)))

(defun nreverse (l)
  (let ((result nil))
    (%while l
      (let ((next (cdr l))) (rplacd l result) (setq result l) (setq l next)))
    result))

(defun reverse (l)
  (let ((result nil))
    (%while l (setq result (cons (car l) result)) (setq l (cdr l)))
    result))

(defun append (&rest lists)
  (labels ((two (a b)
             (let ((r (reverse a)))
               (%while r (setq b (cons (car r) b)) (setq r (cdr r)))
               b))
           (all (l)
             (if (cdr l) (two (car l) (all (cdr l))) (car l))))
    (all lists)))

(defun mapcar (f l &rest more)
  (let ((result nil))
    (if more
        (let ((lists (cons l more)))
          (labels ((ended (x) (if x (if (car x) (ended (cdr x)) t) nil)))
            (%while (not (ended lists))
              (setq result (cons (apply f (mapcar #'car lists)) result))
              (setq lists (mapcar #'cdr lists)))))
        (%while l
          (setq result (cons (funcall f (car l)) result))
          (setq l (cdr l))))
    (nreverse result)))

(defmacro cond (&rest clauses)
  (if clauses
      (let ((c (car clauses)))
        (if (cdr c)
            `(if ,(car c) (progn ,@(cdr c)) (cond ,@(cdr clauses)))
            `(or ,(car c) (cond ,@(cdr clauses)))))
      nil))

(defmacro and (&rest forms)
  (cond ((null forms) t)
        ((null (cdr forms)) (car forms))
        (t `(if ,(car forms) (and ,@(cdr forms)) nil))))

(defmacro or (&rest forms)
  (cond ((null forms) nil)
        ((null (cdr forms)) (car forms))
        (t (let ((v (gensym)))
             `(let ((,v ,(car forms))) (if ,v ,v (or ,@(cdr forms))))))))

(defmacro prog1 (first &rest body)
  (let ((v (gensym))) `(let ((,v ,first)) ,@body ,v)))

(defmacro case (key &rest clauses)
  (let ((k (gensym)))
    (labels ((test (what)
               (cond ((or (eq what t) (eq what 'otherwise)) t)
                     ((listp what) `(or ,@(mapcar (lambda (w) `(eql ,k ',w)) what)))
                     (t `(eql ,k ',what)))))
      `(let ((,k ,key))
         (cond ,@(mapcar (lambda (c) `(,(test (car c)) ,@(or (cdr c) '(nil)))) clauses))))))

(defmacro ecase (key &rest clauses)
  (let ((k (gensym)))
    `(let ((,k ,key)) (case ,k ,@clauses (t (error "ecase : nothing matches" ,k))))))

(defmacro dolist ((variable list &optional result) &rest body)
  (let ((l (gensym)))
    `(block nil
       (let ((,l ,list))
         (%while ,l
           (let ((,variable (car ,l))) ,@body)
           (setq ,l (cdr ,l)))
         ,result))))

(defmacro dotimes ((variable count &optional result) &rest body)
  (let ((i (gensym)) (n (gensym)))
    `(block nil
       (let ((,i 0) (,n ,count))
         (%while (< ,i ,n)
           (let ((,variable ,i)) ,@body)
           (setq ,i (+ ,i 1)))
         (let ((,variable ,i)) ,result)))))

(defmacro multiple-value-bind (variables form &rest body)
  (let ((ignored (gensym)))
    `(multiple-value-call (lambda (&optional ,@variables &rest ,ignored) ,@body) ,form)))

(defmacro destructuring-bind (pattern form &rest body)
  `(apply (lambda ,pattern ,@body) ,form))

;;; setf. A place is a variable, a macro, or something whose name has a %setf function, which is given
;;; the arguments and then the value.

(defmacro defsetf (name setter) `(%put ',name '%setf ',setter))

(defsetf car %set-car)
(defsetf cdr %set-cdr)
(defsetf get %put)
(defsetf gethash %puthash)
(defsetf aref %aset)
(defsetf svref %aset)
(defsetf cadr %set-cadr)
(defsetf cddr %set-cddr)

(defun %set-car (c v) (rplaca c v) v)
(defun %set-cdr (c v) (rplacd c v) v)
(defun %set-cadr (c v) (rplaca (cdr c) v) v)
(defun %set-cddr (c v) (rplacd (cdr c) v) v)

(defmacro setf (&rest pairs)
  (labels ((one (place value)
             (cond ((symbolp place) `(setq ,place ,value))
                   ((get (car place) '%setf) `(,(get (car place) '%setf) ,@(cdr place) ,value))
                   ((macro-function (car place)) (one (macroexpand-1 place) value))
                   (t (error "setf can't change" place))))
           (all (l) (if l (cons (one (car l) (cadr l)) (all (cddr l))) nil)))
    (if (cddr pairs) (cons 'progn (all pairs)) (one (car pairs) (cadr pairs)))))

;;; These work out the place twice, so it must have no side effects. runtime/library.lisp has better ones.

(defmacro incf (place &optional (by 1)) `(setf ,place (+ ,place ,by)))
(defmacro decf (place &optional (by 1)) `(setf ,place (- ,place ,by)))
(defmacro push (value place) `(setf ,place (cons ,value ,place)))
(defmacro pop (place) `(prog1 (car ,place) (setf ,place (cdr ,place))))

(defun 1+ (n) (+ n 1))
(defun 1- (n) (- n 1))
(defun /= (a b) (not (= a b)))
(defun zerop (n) (= n 0))
(defun max (a &rest more) (dolist (b more a) (when (> b a) (setq a b))))
(defun min (a &rest more) (dolist (b more a) (when (< b a) (setq a b))))

(defun nthcdr (n l) (%while (> n 0) (setq l (cdr l)) (setq n (- n 1))) l)
(defun nth (n l) (car (nthcdr n l)))
(defun last (l) (%while (consp (cdr l)) (setq l (cdr l))) l)

(defun member (x l &key (test #'eql))
  (%while (and l (not (funcall test x (car l)))) (setq l (cdr l)))
  l)

(defun assoc (x l &key (test #'eql))
  (dolist (pair l nil) (when (and pair (funcall test x (car pair))) (return pair))))

(defun position (x l &key (test #'eql))
  (let ((i 0)) (dolist (y l nil) (when (funcall test x y) (return i)) (setq i (+ i 1)))))

(defun remove-if (f l)
  (let ((r nil)) (dolist (x l (nreverse r)) (unless (funcall f x) (push x r)))))
(defun remove-if-not (f l) (remove-if (lambda (x) (not (funcall f x))) l))
(defun mapc (f l) (dolist (x l l) (funcall f x)))
(defun mapcan (f l) (apply #'append (mapcar f l)))

;;; What defstruct (runtime/structures.lisp) needs when it is expanded

(defun %name (&rest parts) (intern (apply #'%concatenate parts)))

(defun %structure-type (name parent slots)
  (setf (get name '%parent) parent) (setf (get name '%slots) slots) name)

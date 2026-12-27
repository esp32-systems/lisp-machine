;;; *******************************************************************************************
;;;
;;;     Name :      structures.lisp
;;;     Purpose :   defstruct, types, and errors that can be caught.
;;;     Date :      27th December 2026
;;;     Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
;;;
;;; *******************************************************************************************

;;; A structure's first slot is the name of its type, and the others are its slots. What a type includes,
;;; and its slots, are on its property list.

(defun %is-a (x type)
  (and (%structurep x)
       (let ((n (%slot x 0)))
         (%while (and n (not (eq n type))) (setq n (get n '%parent)))
         n)))

(defun %make-structure (type &rest values)
  (let ((s (%service 2 8 (+ 1 (length values)) nil)) (i 1))
    (%set-slot s 0 type)
    (dolist (v values s) (%set-slot s i v) (setq i (+ i 1)))))

(defun %structure-slot (x type i)
  (if (%is-a x type) (%slot x i) (%wrong-type x type)))
(defun %set-structure-slot (x type i v)
  (if (%is-a x type) (%set-slot x i v) (%wrong-type x type)))

;;; (defstruct name slot (slot default) ...) or (defstruct (name (:include parent)) ...). It makes
;;; make-<name>, <name>-p, copy-<name>, and <name>-<slot>, which setf can change.

(defmacro defstruct (what &rest slots)
  (let* ((name (if (consp what) (car what) what))
         (parent (if (consp what) (cadr (assoc :include (cdr what))) nil))
         (all (append (if parent (get parent '%slots) nil) (mapcar (lambda (s) (if (consp s) s (list s nil))) slots)))
         (i 0))
    (%structure-type name parent all)                   ; now, as what comes after may include it
    `(progn
       (%structure-type ',name ',parent ',all)
       (defun ,(%name 'make- name) (&key ,@all) (%make-structure ',name ,@(mapcar #'car all)))
       (defun ,(%name name '-p) (x) (if (%is-a x ',name) t nil))
       (defun ,(%name 'copy- name) (x) (%copy-structure x))
       ,@(mapcan (lambda (s)
                   (setq i (+ i 1))
                   (let ((get (%name name '- (car s))) (set (%name '%set- name '- (car s))))
                     `((defun ,get (x) (%structure-slot x ',name ,i))
                       (defun ,set (x v) (%set-structure-slot x ',name ,i v))
                       (defsetf ,get ,set))))
                 all)
       ',name)))

(defun %copy-structure (x)
  (let* ((n (%size x)) (new (%service 2 8 n nil)))
    (dotimes (i n new) (%set-slot new i (%slot x i)))))

(defun typep (x type)
  (cond ((consp type)
         (case (car type)
           (or (dolist (y (cdr type) nil) (when (typep x y) (return t))))
           (and (dolist (y (cdr type) t) (unless (typep x y) (return nil))))
           (not (not (typep x (cadr type))))
           (member (if (member x (cdr type)) t nil))
           (t (error "typep doesn't know the type" type))))
        ((eq type t) t)
        ((get type '%tester) (if (funcall (get type '%tester) x) t nil))
        (t (if (%is-a x type) t nil))))

(dolist (p (list (cons 'null #'null) (cons 'cons #'consp) (cons 'list #'listp) (cons 'symbol #'symbolp)
                 (cons 'keyword #'keywordp) (cons 'integer #'integerp) (cons 'float #'floatp) (cons 'string #'stringp)
                 (cons 'vector #'vectorp) (cons 'character #'characterp) (cons 'function #'functionp) (cons 'atom #'atom)
                 (cons 'fixnum (lambda (x) (%fixnump x))) (cons 'number (lambda (x) (or (integerp x) (floatp x))))
                 (cons 'hash-table #'hash-table-p)))
  (setf (get (car p) '%tester) (cdr p)))

;;; Conditions are structures

(defstruct condition message things)
(defstruct (error (:include condition)))
(defstruct (simple-error (:include error)))
(defstruct (type-error (:include error)) datum expected-type)
(defstruct (kernel-error (:include error)))
(defstruct (end-of-text (:include error)))              ; reading stopped in the middle of something
(defmacro define-condition (name parents slots &rest options)
  `(defstruct (,name (:include ,(or (car parents) 'condition))) ,@(mapcar (lambda (s) (if (consp s) (car s) s)) slots)))

(defvar *handlers* nil)                                 ; (type . tag or function), the newest first
(defvar *debugger* nil)                                 ; what to call with a condition that nothing handles

(defun signal (c)
  (let ((l *handlers*))
    (%while l
      (let ((h (car l)))
        (setq l (cdr l))
        (when (typep c (car h))
          (if (functionp (cdr h))
              (let ((*handlers* l)) (funcall (cdr h) c))
              (%throw (cdr h) c)))))
    nil))

(defvar *report-with* nil)                              ; the library's, which knows about ~a and the rest

(defun report (c)                                       ; a condition, as text
  (cond
    ((and *report-with* (condition-p c) (stringp (condition-message c)))
      (funcall *report-with* (condition-message c) (condition-things c)))
    ((condition-p c)
      (apply #'%concatenate (or (condition-message c) (%slot c 0))
             (mapcan (lambda (x) (list " " (%shown x t))) (condition-things c))))
    (t (%shown c nil))))

(defun error (what &rest things)
  (let ((c (cond ((condition-p what) what)
                 ((symbolp what) (apply (%function-of (%name 'make- what)) things))
                 (t (make-simple-error :message what :things things)))))
    (signal c)
    (if *debugger* (funcall *debugger* c))
    (setq *print-to* t)
    (princ "Error : ") (princ (report c)) (terpri)
    (%exit 2)))

(defun %wrong-type (x type)
  (error (make-type-error :message (%concatenate (%shown x t) " isn't a " type) :datum x :expected-type type)))

(defun %kernel-error (text value type where)
  (if type (%wrong-type value type)
      (error (make-kernel-error :message (%concatenate text (if value " " "") (if value (%shown value t) "") ", in " where)))))
(%service 8 #'%kernel-error nil nil)

(defmacro handler-case (form &rest clauses)
  (let ((tag (gensym)) (c (gensym)) (b (gensym)))
    `(block ,b
       (let* ((,tag (list nil))
              (,c (catch ,tag
                    (return-from ,b
                      (let ((*handlers* (cons (cons '(or ,@(mapcar #'car clauses)) ,tag) *handlers*))) ,form)))))
         (cond ,@(mapcar (lambda (k)
                           `((typep ,c ',(car k))
                             (let ,(if (cadr k) (list (list (car (cadr k)) c)) nil) ,@(cddr k))))
                         clauses))))))

(defmacro handler-bind (bindings &rest body)
  `(let ((*handlers* (append (list ,@(mapcar (lambda (b) `(cons ',(car b) ,(cadr b))) bindings)) *handlers*))) ,@body))

(defmacro ignore-errors (&rest body)
  (let ((c (gensym))) `(handler-case (progn ,@body) (error (,c) (values nil ,c)))))

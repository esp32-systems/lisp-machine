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

;;; Is it a structure of a type, or of one that includes it ?
;;;
;;;     x        anything
;;;     type     the type's name
;;;     Returns  true or NIL
(defun %is-a (x type)
  (and (%structurep x)
       (let ((n (%slot x 0)) (order (get (%slot x 0) '%precedence)))
         (when order (setq n (if (member type order) type nil)))
         (%while (and n (not (eq n type))) (setq n (get n '%parent)))
         n)))

;;; Make a structure.
;;;
;;;     type    its type's name
;;;     values  its slots, in order
(defun %make-structure (type &rest values)
  (let ((s (%service 2 8 (+ 1 (length values)) nil)) (i 1))
    (%set-slot s 0 type)
    (dolist (v values s) (%set-slot s i v) (setq i (+ i 1)))))

;;; Read a slot, with a check of the type. The functions that defstruct makes come to this.
;;;
;;;     x     the structure
;;;     type  the type that it has to be
;;;     i     the slot's number, from 1
(defun %structure-slot (x type i)
  (if (%is-a x type) (%slot x i) (%wrong-type x type)))

;;; Change a slot, with a check of the type.
;;;
;;;     x        the structure
;;;     type     the type that it has to be
;;;     i        the slot's number, from 1
;;;     v        its new value
;;;     Returns  v
(defun %set-structure-slot (x type i v)
  (if (%is-a x type) (%set-slot x i v) (%wrong-type x type)))

;;; (defstruct name slot (slot default) ...) or (defstruct (name (:include parent)) ...). It makes
;;; make-<name>, <name>-p, copy-<name>, and <name>-<slot>, which setf can change.

;;; Define a type of structure.
;;;
;;;     what     its name, or (name (:include parent)) to have another's slots as well
;;;     slots    each is a name, or (name default)
;;;     Returns  the name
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

;;; Copy a structure. What is in its slots is shared.
;;;
;;;     x  the structure
(defun %copy-structure (x)
  (let* ((n (%size x)) (new (%service 2 8 n nil)))
    (dotimes (i n new) (%set-slot new i (%slot x i)))))

;;; Is something of a type ?
;;;
;;;     x     anything
;;;     type  a type's name, or (or type ...), (and type ...), (not type) or (member thing ...)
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

;;; What every condition is. message is its text, and things are what it is about.
(defstruct condition message things)

;;; Every error's type.
(defstruct (error (:include condition)))

;;; What error makes when it is given text.
(defstruct (simple-error (:include error)))

;;; Something was of the wrong type. datum is what it was, and expected-type what it should have been.
(defstruct (type-error (:include error)) datum expected-type)

;;; An error that the kernel found, in C.
(defstruct (kernel-error (:include error)))

;;; Reading stopped in the middle of something. The listener then waits for the rest.
(defstruct (end-of-text (:include error)))

;;; Define a type of condition, as a structure.
;;;
;;;     name     its name
;;;     parents  what it is a kind of, of which only the first is used
;;;     slots    their names, or lists that start with them
;;;     options  are ignored
(defmacro define-condition (name parents slots &rest options)
  `(defstruct (,name (:include ,(or (car parents) 'condition))) ,@(mapcar (lambda (s) (if (consp s) (car s) s)) slots)))

;;; What handles conditions now, as (type . tag) from handler-case, or (type . function) from handler-bind, the
;;; newest first.
(defvar *handlers* nil)

;;; The function to call with a condition that nothing has handled.
(defvar *debugger* nil)

;;; Offer a condition to the handlers, the newest first. One from handler-case doesn't come back. While a function
;;; runs, only the handlers older than it are there.
;;;
;;;     c        the condition
;;;     Returns  NIL, if nothing took it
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

;;; How a message is filled in. The library sets it, as format is there.
(defvar *report-with* nil)

;;; What a condition says. Ours, not Common Lisp's, where printing the condition does it.
;;;
;;;     c        the condition
;;;     Returns  a string
(defun report (c)
  (cond
    ((and *report-with* (condition-p c) (stringp (condition-message c)))
      (funcall *report-with* (condition-message c) (condition-things c)))
    ((condition-p c)
      (apply #'%concatenate (or (condition-message c) (%slot c 0))
             (mapcan (lambda (x) (list " " (%shown x t))) (condition-things c))))
    (t (%shown c nil))))

;;; A function of a condition that is called when an error reaches a listener, or ends a thread, before anything is undone. Or NIL.
(defvar *note-error* nil)

;;; Do something, and if there is an error that it doesn't handle, note where, before anything is undone.
;;;
;;;     body  what to do
(defmacro %noting-errors (&rest body)
  `(let ((*handlers* (append (list (cons 'error (lambda (c) (when *note-error* (funcall *note-error* c))))) *handlers*))) ,@body))

;;; Report an error. If nothing handles it, it goes to *debugger*, and if there is none Lisp ends.
;;;
;;;     what    text, which can have ~a and the rest in it, or a condition, or the name of a type of condition
;;;     things  what fills in the text, or the slots of that type
(defun error (what &rest things)
  (let ((c (cond ((condition-p what) what)
                 ((symbolp what) (apply (%function-of (%name 'make- what)) things))
                 (t (make-simple-error :message what :things things)))))
    (signal c)
    (if *debugger* (funcall *debugger* c))
    (setq *standard-output* *terminal-io*)
    (princ "Error : ") (princ (report c)) (terpri)
    (%exit 2)))

;;; Report that something is of the wrong type.
;;;
;;;     x     what it is
;;;     type  what it should have been
(defun %wrong-type (x type)
  (error (make-type-error :message (%concatenate (%shown x t) " isn't a " type) :datum x :expected-type type)))

;;; What the kernel calls when it finds an error.
;;;
;;;     text   what is wrong
;;;     value  what it is wrong with, or NIL
;;;     type   the type that it should have been, or NIL if it isn't about a type
;;;     where  the name of the function that was running
(defun %kernel-error (text value type where)
  (if type (%wrong-type value type)
      (error (make-kernel-error :message (%concatenate text (if value " " "") (if value (%shown value t) "") ", in " where)))))
(%service 8 #'%kernel-error nil nil)

;;; Do something, and if there is an error, leave it and do something else.
;;;
;;;     form     what to try
;;;     clauses  each is (type (variable) form ...), and the variable is the condition
;;;     Returns  the form's values, or those of the clause that was used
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

;;; Call a function if there is a condition, while everything is still as it was.
;;;
;;;     bindings  each is (type function)
;;;     body      what to do meanwhile
(defmacro handler-bind (bindings &rest body)
  `(let ((*handlers* (append (list ,@(mapcar (lambda (b) `(cons ',(car b) ,(cadr b))) bindings)) *handlers*))) ,@body))

;;; Do something, and carry on if there is an error.
;;;
;;;     body     what to do
;;;     Returns  its values, or NIL and the condition
(defmacro ignore-errors (&rest body)
  (let ((c (gensym))) `(handler-case (progn ,@body) (error (,c) (values nil ,c)))))

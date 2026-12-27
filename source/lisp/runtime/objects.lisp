;;; *******************************************************************************************
;;;
;;;     Name :      objects.lisp
;;;     Purpose :   Classes, instances, generic functions and methods : a simple CLOS.
;;;     Date :      27th December 2026
;;;     Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
;;;
;;; *******************************************************************************************
;;;
;;;     A class is a structure on its name's property list, as %class. An instance is a structure too : its class's name, the
;;;     list of slot names that it was made with, and a vector of their values. When a class is defined again that list is no
;;;     longer the class's own, so the instance is brought up to date the next time that it is used.
;;;
;;;     A generic function is an ordinary function that looks at its arguments' classes, and remembers what it found for each
;;;     combination. Its methods are on its name's property list, as %generic.

;;; A class. supers are names. direct is its own slots and slots includes those that it inherits, each as (name initargs initform-function).
;;; names is the slots' names in the order that instances have them.
(defstruct class name supers direct slots names)

;;; A generic function. methods are lists of (qualifier specialisers function), and cache is what was worked out for each list
;;; of classes, or NIL if a method depends on a particular object.
(defstruct generic name methods cache)

;;; Classes, and the order of them

;;; Find a class.
;;;
;;;     name     its name
;;;     errorp   NIL to return NIL if there isn't one. Otherwise it is an error
;;;     Returns  the class
(defun find-class (name &optional (errorp t))
  (or (get name '%class) (if errorp (error "there is no class called ~a" name) nil)))

;;; Every class that a class is, the most particular first. A class comes before what it inherits from, and those stay in the
;;; order that they were given in. One that is reached twice goes where it was last.
;;;
;;;     name     the class's name, or a structure's
;;;     Returns  a list of names, without T
(defun %precedence (name)
  (let ((class (get name '%class)))
    (cons name
          (if class (remove-duplicates (mapcan #'%precedence (class-supers class)))
              (if (get name '%parent) (%precedence (get name '%parent)) nil)))))

;;; What something is, the most particular type first.
;;;
;;;     x        anything
;;;     Returns  a list of names, ending with T
(defun %types-of (x)
  (cond ((%structurep x) (append (or (get (%slot x 0) '%precedence) (%precedence (%slot x 0))) '(t)))
        ((null x) '(null symbol list t)) ((consp x) '(cons list t))
        ((integerp x) '(integer number t)) ((floatp x) '(float number t))
        ((keywordp x) '(keyword symbol t)) ((symbolp x) '(symbol t))
        ((stringp x) '(string t)) ((characterp x) '(character t)) ((vectorp x) '(vector t))
        ((functionp x) '(function t)) (t '(t))))

;;; The most particular type of something, which is what methods are remembered by.
;;;
;;;     x  anything
(defun %kind-of (x) (if (%structurep x) (%slot x 0) (car (%types-of x))))

;;; The name of something's class. Common Lisp's returns the class itself.
;;;
;;;     x  anything
(defun class-of (x) (%kind-of x))

;;; Turn a slot of a defclass into what a class keeps.
;;;
;;;     slot     a name, or (name option value ...)
;;;     Returns  a form that makes (name initargs initform-function)
(defun %slot-form (slot)
  (let ((name (if (consp slot) (car slot) slot)) (options (if (consp slot) (cdr slot) nil)) (initargs nil) (initform nil))
    (%while options
      (case (car options)
        (:initarg (push (cadr options) initargs))
        (:initform (setq initform `(lambda () ,(cadr options))))
        ((:accessor :reader :writer :documentation :type) nil)
        (:allocation (unless (eq (cadr options) :instance) (error "only :allocation :instance is here")))
        (t (error "defclass doesn't know the option ~a" (car options))))
      (setq options (cddr options)))
    `(list ',name ',initargs ,initform)))

;;; The methods that read and change a slot.
;;;
;;;     class    the class's name
;;;     slot     as defclass has it
;;;     Returns  a list of forms
(defun %slot-methods (class slot)
  (let ((forms nil) (name (if (consp slot) (car slot) slot)) (options (if (consp slot) (cdr slot) nil)))
    (%while options
      (let ((option (car options)) (f (cadr options)))
        (when (member option '(:accessor :reader))
          (push `(defmethod ,f ((object ,class)) (slot-value object ',name)) forms))
        (when (eq option :accessor)
          (push `(defmethod (setf ,f) (value (object ,class)) (setf (slot-value object ',name) value)) forms))
        (when (eq option :writer)
          (push `(defmethod ,f (value (object ,class)) (setf (slot-value object ',name) value)) forms)))
      (setq options (cddr options)))
    forms))

;;; Define a class. It can be done again at any time : instances get the new slots, and keep the values of those that stay.
;;;
;;;     name     its name
;;;     supers   the classes that it inherits from
;;;     slots    each is a name, or (name option value ...), with :initarg, :initform, :accessor, :reader and :writer
;;;     options  are ignored
;;;     Returns  the name
(defmacro defclass (name supers slots &rest options)
  `(progn
     (%define-class ',name ',supers (list ,@(mapcar #'%slot-form slots)))
     ,@(mapcan (lambda (s) (%slot-methods name s)) slots)
     ',name))

;;; What defclass does when it is run.
;;;
;;;     name    the class's name
;;;     supers  the names of those that it inherits from
;;;     direct  its own slots, as a class keeps them
(defun %define-class (name supers direct)
  (dolist (s supers) (find-class s))
  (when (or (get name '%system) (get name '%tester)) (%may-define name))
  (%put name '%class (make-class :name name :supers supers :direct direct))
  (%finish-class name)
  (dolist (other *classes*) (when (member name (get other '%precedence)) (%finish-class other)))
  (pushnew name *classes*)
  (dolist (g *generics*) (%forget g))
  name)

;;; The names of every class, so that those which inherit from one that changes can be found.
(defvar *classes* nil)

;;; The names of every generic function.
(defvar *generics* nil)

;;; Work out what a class inherits.
;;;
;;;     name  the class's name
(defun %finish-class (name)
  (let ((class (get name '%class)) (order (%precedence name)) (slots nil))
    (dolist (c (reverse order))                         ; the least particular first, so that its slots keep their places
      (dolist (s (class-direct (find-class c)))
        (let ((old (assoc (car s) slots)))
          (if old
              (setq slots (mapcar (lambda (x) (if (eq x old) (list (car s) (append (cadr s) (cadr old)) (or (caddr s) (caddr old))) x)) slots))
              (setq slots (append slots (list s)))))))
    (%put name '%precedence order)
    (%set-slot class 4 slots)
    (%set-slot class 5 (mapcar #'car slots))))

;;; Instances

;;; Is it an instance of a class, and not another kind of structure ?
;;;
;;;     x  anything
(defun %instancep (x) (and (%structurep x) (get (%slot x 0) '%class) (= (%size x) 3)))

;;; Bring an instance up to date, if its class has been defined again.
;;;
;;;     x        the instance
;;;     Returns  the names of its slots
(defun %up-to-date (x)
  (unless (%instancep x) (%wrong-type x 'instance))
  (let* ((class (get (%slot x 0) '%class)) (names (class-names class)) (old (%slot x 1)))
    (unless (eq names old)
      (let ((values (make-array (length names))) (i 0))
        (dolist (s (class-slots class))
          (let ((was (position (car s) old)))
            (%set-slot values i (cond (was (%slot (%slot x 2) was)) ((caddr s) (funcall (caddr s))) (t '%unbound-slot))))
          (setq i (+ i 1)))
        (%set-slot x 2 values) (%set-slot x 1 names)))
    names))

;;; Where a slot is in an instance.
;;;
;;;     x        the instance
;;;     name     the slot's name
;;;     Returns  its number in the vector of values. It is an error if there isn't one
(defun %slot-place (x name)
  (or (position name (%up-to-date x)) (error "~a has no slot called ~a" (%slot x 0) name)))

;;; Read a slot of an instance. setf can change it.
;;;
;;;     x     the instance
;;;     name  the slot's name
(defun slot-value (x name)
  (let* ((i (%slot-place x name)) (v (%slot (%slot x 2) i))) ; in this order, as finding the place may replace the values
    (if (eq v '%unbound-slot) (error "the slot ~a of ~a has no value" name (%slot x 0)) v)))

;;; What setf does for slot-value.
;;;
;;;     x        the instance
;;;     name     the slot's name
;;;     v        its new value
;;;     Returns  v
(defun %set-slot-value (x name v) (let ((i (%slot-place x name))) (%set-slot (%slot x 2) i v)))
(defsetf slot-value %set-slot-value)

;;; Has a slot got a value ?
;;;
;;;     x     the instance
;;;     name  the slot's name
(defun slot-boundp (x name) (let ((i (%slot-place x name))) (not (eq (%slot (%slot x 2) i) '%unbound-slot))))

;;; Take a slot's value away.
;;;
;;;     x        the instance
;;;     name     the slot's name
;;;     Returns  the instance
(defun slot-makunbound (x name) (%set-slot-value x name '%unbound-slot) x)

;;; Use slots as if they were variables.
;;;
;;;     slots  their names, or (variable name)
;;;     x      the instance
;;;     body   what to do. setf and setq of one of them change the slot
(defmacro with-slots (slots x &rest body)
  (let ((g (gensym)))
    `(let ((,g ,x))
       (symbol-macrolet ,(mapcar (lambda (s) (if (consp s) (list (car s) `(slot-value ,g ',(cadr s))) (list s `(slot-value ,g ',s)))) slots)
         ,@body))))

;;; Use accessors as if they were variables.
;;;
;;;     slots  each is (variable accessor)
;;;     x      the instance
;;;     body   what to do
(defmacro with-accessors (slots x &rest body)
  (let ((g (gensym)))
    `(let ((,g ,x)) (symbol-macrolet ,(mapcar (lambda (s) (list (car s) (list (cadr s) g))) slots) ,@body))))

;;; Make an instance of a class.
;;;
;;;     name      the class's name
;;;     initargs  each slot's :initarg and its value. initialize-instance gets them too
;;;     Returns   the instance
(defun make-instance (name &rest initargs)
  (let* ((class (find-class name)) (names (class-names class)) (values (make-array (length names) :initial-element '%unbound-slot))
         (x (%make-structure name names values)))
    (apply #'initialize-instance x initargs)
    x))

;;; Give an instance's slots their first values : what initialize-instance does if nobody has a method in place of it.
;;;
;;;     x         the instance
;;;     initargs  as for make-instance
;;;     Returns   the instance
(defun %fill-instance (x initargs)
  (let ((i 0) (slots (class-slots (find-class (%slot x 0)))))
    (dolist (s slots)
      (let ((given (dolist (k (cadr s) nil) (let ((l (%find-key initargs k))) (when l (return l))))))
        (cond (given (%set-slot (%slot x 2) i (cadr given)))
              ((caddr s) (%set-slot (%slot x 2) i (funcall (caddr s))))))
      (setq i (+ i 1)))
    x))

;;; Generic functions

;;; The symbol that has a function's generic function : its own name, or for (setf name) one made from it.
;;;
;;;     name  a symbol, or (setf symbol)
(defun %function-symbol (name) (if (consp name) (%setf-symbol (cadr name)) name))

;;; Find a generic function, or make one.
;;;
;;;     name     its symbol
;;;     Returns  the generic
(defun %generic (name)
  (or (get name '%generic)
      (let ((g (make-generic :name name :cache (make-hash-table :test 'equal))))
        (%may-define name)
        (%put name '%generic g)
        (%set-slot name 1 (lambda (&rest arguments) (%dispatch g arguments)))
        (pushnew name *generics*)
        g)))

;;; Forget what a generic function has worked out, as something has changed.
;;;
;;;     name  its symbol
(defun %forget (name)
  (let ((g (get name '%generic)))
    (%set-slot g 3 (if (some (lambda (m) (some #'consp (cadr m))) (generic-methods g)) nil (make-hash-table :test 'equal)))))

;;; Say that a function is generic. defmethod does it too, so this is only needed to describe one.
;;;
;;;     name        its name, or (setf name)
;;;     parameters  its parameters
;;;     options     are ignored, but for (:method ...)
;;;     Returns     the name
(defmacro defgeneric (name parameters &rest options)
  `(progn ,(if (consp name) `(%setf-symbol ',(cadr name)) nil)
          (%generic (%function-symbol ',name))
          ,@(mapcan (lambda (o) (if (eq (car o) :method) (list `(defmethod ,name ,@(cdr o))) nil)) options)
          ',name))

;;; Define a method : what a generic function does for arguments of some classes. In it, (call-next-method) does what the next
;;; most particular one would have done, and (next-method-p) says whether there is one.
;;;
;;;     name     the function's name, or (setf name)
;;;     rest     :before, :after or :around if it is one of those, then the parameters, then the body. A required parameter can
;;;              be (name class), or (name (eql thing))
;;;     Returns  the name
(defmacro defmethod (name &rest rest)
  (let* ((qualifier (if (consp (car rest)) nil (if (car rest) (pop rest) nil))) (parameters (pop rest)) (required nil) (l parameters))
    (%while (and (consp l) (not (member (car l) '(&optional &rest &key &body)))) (push (pop l) required))
    (setq required (nreverse required))
    `(progn
       (%add-method (%function-symbol ',name) ',qualifier
                    (list ,@(mapcar (lambda (p) (cond ((atom p) t) ((consp (cadr p)) `(list 'eql ,(cadr (cadr p)))) (t `',(cadr p)))) required))
                    (lambda (next arguments)
                      (flet ((call-next-method (&rest others)
                               (if next (funcall next (or others arguments)) (error "there is no next method, in ~a" ',name)))
                             (next-method-p () (if next t nil)))
                        (apply (lambda (,@(mapcar (lambda (p) (if (consp p) (car p) p)) required) ,@l)
                                 (block ,(if (consp name) (cadr name) name) ,@rest))
                               arguments))))
       ',name)))

;;; What defmethod does when it is run. A method with the same qualifier and classes is replaced.
;;;
;;;     name       the generic function's symbol
;;;     qualifier  :before, :after, :around or NIL
;;;     types      a class's name, T or (eql thing) for each required parameter
;;;     f          a function of the next method, or NIL, and the list of arguments
(defun %add-method (name qualifier types f)
  (dolist (type types)
    (unless (or (eq type t) (consp type) (get type '%class) (get type '%tester) (get type '%is-structure)) (error "there is no class called ~a" type)))
  (let ((g (%generic name)))
    (%set-slot g 2 (cons (list qualifier types f)
                         (remove-if (lambda (m) (and (eq (car m) qualifier) (equal (cadr m) types))) (generic-methods g))))
    (%forget name)))

;;; How well a method suits some arguments.
;;;
;;;     types      the method's classes
;;;     arguments  the arguments
;;;     Returns    a number for each parameter, less being more particular, or NIL if it doesn't suit them
(defun %suits (types arguments)
  (let ((r nil))
    (block nil
      (dolist (type types (or (nreverse r) '(0)))
        (let ((n (if (null arguments) nil
                     (if (consp type) (if (eql (car arguments) (cadr type)) -1 nil) (position type (%types-of (car arguments)))))))
          (unless n (return nil))
          (push n r) (setq arguments (cdr arguments)))))))

;;; Does one method go before another ? The first parameter counts most.
;;;
;;;     a  a method's numbers, from %suits
;;;     b  another's
(defun %goes-before (a b)
  (%while (and a b (= (car a) (car b))) (setq a (cdr a)) (setq b (cdr b)))
  (and a b (< (car a) (car b))))

;;; Join methods, so that each has the next.
;;;
;;;     methods  their functions, the most particular first
;;;     end      what the last one's next is, a function of the list of arguments, or NIL
;;;     Returns  a function of the list of arguments
(defun %chain (methods end)
  (if (null methods) end
      (let ((f (car methods)) (next (%chain (cdr methods) end))) (lambda (arguments) (funcall f next arguments)))))

;;; Work out what a generic function does with some arguments : any :around methods, then every :before, the most particular
;;; method, and every :after, the least particular first.
;;;
;;;     g          the generic
;;;     arguments  the arguments
;;;     Returns    a function of the list of arguments
(defun %effective-method (g arguments)
  (let ((found nil))
    (dolist (m (generic-methods g))
      (let ((n (%suits (cadr m) arguments))) (when n (push (cons n m) found))))
    (setq found (sort found #'%goes-before :key #'car))
    (labels ((having (qualifier) (mapcan (lambda (x) (if (eq (cadr x) qualifier) (list (cadddr x)) nil)) found)))
      (let ((primary (%chain (having nil) nil)) (before (having :before)) (after (reverse (having :after))) (name (generic-name g)))
        (unless primary (error "~a has no method for ~a" name (mapcar #'%kind-of arguments)))
        (%chain (having :around)
                (if (or before after)
                    (lambda (arguments)
                      (dolist (f before) (funcall f nil arguments))
                      (multiple-value-prog1 (funcall primary arguments)
                        (dolist (f after) (funcall f nil arguments))))
                    primary))))))

;;; Call a generic function.
;;;
;;;     g          the generic
;;;     arguments  the arguments
;;;     Returns    what the methods do
(defun %dispatch (g arguments)
  (let ((cache (generic-cache g)))
    (if (null cache) (funcall (%effective-method g arguments) arguments)
        (let* ((key (mapcar #'%kind-of arguments)) (f (gethash key cache)))
          (unless f (setq f (%effective-method g arguments)) (%puthash key cache f))
          (funcall f arguments)))))

;;; What the system does with instances. These can have methods of your own

;;; Called by make-instance with a new instance, and the same arguments. An :after method is the usual way to add to it.
(defmethod initialize-instance (x &rest initargs) (%fill-instance x initargs))

;;; Print something. A method for a class says how its instances are to look. The stream is where to, for format.
(defmethod print-object (x stream)
  (cond ((package-p x) (format stream "#<PACKAGE ~a>" (package-name x)))
        ((or (%instancep x) (hash-table-p x)) (format stream "#<~a>" (%slot x 0)))
        (t (format stream "#S(~a" (%slot x 0))
           (let ((i 0))
             (dolist (s (get (%slot x 0) '%slots)) (setq i (+ i 1)) (format stream " :~a ~s" (car s) (%slot x i))))
           (format stream ")")))
  x)

;;; Print a structure of any kind. The printer calls it. While the printer is making a string there is no stream, so one is made.
(setq *write-structure*
  (lambda (x)
    (if (listp *standard-output*)
        (%write-string (let ((*standard-output* (make-string-output-stream))) (print-object x *standard-output*) (get-output-stream-string *standard-output*)))
        (print-object x *standard-output*))))

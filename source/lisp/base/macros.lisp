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

;;; Is it false ? The same as null, but it reads better of an answer than of a list.
;;;
;;;     x        anything
;;;     Returns  T if x is NIL, and NIL if it is anything else
(defun not (x) (if x nil t))

;;; Is it the empty list ?
;;;
;;;     x        anything
;;;     Returns  T if x is NIL
(defun null (x) (if x nil t))

;;; Is it anything but a cons ? NIL is an atom, although it is a list too.
;;;
;;;     x        anything
;;;     Returns  T if x isn't a cons
(defun atom (x) (if (consp x) nil t))

;;; Is it a list ? Only the first cons is looked at, so (1 . 2) is taken for one.
;;;
;;;     x        anything
;;;     Returns  T if x is a cons or NIL
(defun listp (x) (if x (consp x) t))

;;; The car of the car.
;;;
;;;     x  a list whose first element is a list
(defun caar (x) (car (car x)))

;;; The second element of a list : the car of the cdr.
;;;
;;;     x  a list
(defun cadr (x) (car (cdr x)))

;;; The cdr of the car.
;;;
;;;     x  a list whose first element is a list
(defun cdar (x) (cdr (car x)))

;;; The list without its first two elements.
;;;
;;;     x  a list
(defun cddr (x) (cdr (cdr x)))

;;; The second element of the first element.
;;;
;;;     x  a list whose first element is a list
(defun cadar (x) (car (cdr (car x))))

;;; The third element of a list.
;;;
;;;     x  a list
(defun caddr (x) (car (cdr (cdr x))))

;;; The list without its first three elements.
;;;
;;;     x  a list
(defun cdddr (x) (cdr (cdr (cdr x))))

;;; The fourth element of a list.
;;;
;;;     x  a list
(defun cadddr (x) (car (cdr (cdr (cdr x)))))

;;; The first element of a list, or NIL if it is empty. The same as car.
;;;
;;;     x  a list
(defun first (x) (car x))

;;; The second element of a list, or NIL if there isn't one.
;;;
;;;     x  a list
(defun second (x) (cadr x))

;;; The third element of a list, or NIL if there isn't one.
;;;
;;;     x  a list
(defun third (x) (caddr x))

;;; The fourth element of a list, or NIL if there isn't one.
;;;
;;;     x  a list
(defun fourth (x) (cadddr x))

;;; The list without its first element. The same as cdr.
;;;
;;;     x  a list
(defun rest (x) (cdr x))

;;; As list, but the last argument is the rest of the list, and not an element : (list* 1 2 '(3 4)) is (1 2 3 4).
;;;
;;;     first    the first element
;;;     others   the other elements, and last the list that they go in front of
;;;     Returns  the list
(defun list* (first &rest others)
  (if others (cons first (apply #'list* others)) first))

;;; Do the body if the test is true.
;;;
;;;     test     what to ask
;;;     body     what to do
;;;     Returns  the value of the last form, or NIL if the test is false
(defmacro when (test &rest body) (list 'if test (cons 'progn body)))

;;; Do the body if the test is false.
;;;
;;;     test     what to ask
;;;     body     what to do
;;;     Returns  the value of the last form, or NIL if the test is true
(defmacro unless (test &rest body) (list 'if test nil (cons 'progn body)))

;;; Leave the nearest block called NIL, which every loop has round it.
;;;
;;;     value  what the loop's value is to be, NIL if not given
(defmacro return (&optional value) (list 'return-from nil value))

;;; Repeat while the test is true. Ours, not Common Lisp's. The compiler only knows %while, which has no block for
;;; return to leave.
;;;
;;;     test     asked before each time round
;;;     body     what to repeat
;;;     Returns  NIL, unless return is used
(defmacro while (test &rest body)
  (list 'block nil (list* '%while test body)))

;;; Turn a list round, using its own conses. The old list is spoiled, so use only what is returned.
;;;
;;;     l        the list
;;;     Returns  the same conses, in the opposite order
(defun nreverse (l)
  (let ((result nil))
    (%while l
      (let ((next (cdr l))) (rplacd l result) (setq result l) (setq l next)))
    result))

;;; A new list with the elements in the opposite order. The library's, which takes any sequence, replaces it.
;;;
;;;     l  the list, which isn't changed
(defun reverse (l)
  (let ((result nil))
    (%while l (setq result (cons (car l) result)) (setq l (cdr l)))
    result))

;;; Join lists together. All but the last are copied.
;;;
;;;     lists    the lists
;;;     Returns  one list with all their elements
(defun append (&rest lists)
  (labels ((two (a b)
             (let ((r (reverse a)))
               (%while r (setq b (cons (car r) b)) (setq r (cdr r)))
               b))
           (all (l)
             (if (cdr l) (two (car l) (all (cdr l))) (car l))))
    (all lists)))

;;; Call a function with each element of a list, or with the first of several lists, then their seconds, and so
;;; on, until one ends.
;;;
;;;     f        the function
;;;     l        the list
;;;     more     other lists, one for each further argument that f takes
;;;     Returns  a list of what it returned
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

;;; Do the first clause whose test is true. A clause that is only a test has the test's own value.
;;;
;;;     clauses  each is (test form ...)
;;;     Returns  the value of that clause's last form, or NIL if no test is true
(defmacro cond (&rest clauses)
  (if clauses
      (let ((c (car clauses)))
        (if (cdr c)
            `(if ,(car c) (progn ,@(cdr c)) (cond ,@(cdr clauses)))
            `(or ,(car c) (cond ,@(cdr clauses)))))
      nil))

;;; Are they all true ? It stops at the first that isn't.
;;;
;;;     forms    what to ask, in order
;;;     Returns  the value of the last, or NIL if one of them is
(defmacro and (&rest forms)
  (cond ((null forms) t)
        ((null (cdr forms)) (car forms))
        (t `(if ,(car forms) (and ,@(cdr forms)) nil))))

;;; Is any of them true ? It stops at the first that is.
;;;
;;;     forms    what to ask, in order
;;;     Returns  the value of the first that isn't NIL, or NIL
(defmacro or (&rest forms)
  (cond ((null forms) nil)
        ((null (cdr forms)) (car forms))
        (t (let ((v (gensym)))
             `(let ((,v ,(car forms))) (if ,v ,v (or ,@(cdr forms))))))))

;;; Do several things, but return the value of the first.
;;;
;;;     first  what is worked out first, and returned
;;;     body   what is done after it
(defmacro prog1 (first &rest body)
  (let ((v (gensym))) `(let ((,v ,first)) ,@body ,v)))

;;; Choose by what something is, compared with eql. The keys are not evaluated.
;;;
;;;     key      what to compare
;;;     clauses  each is (key form ...), or ((key key) form ...). T or otherwise as the key is for anything else
;;;     Returns  the value of the clause's last form, or NIL if none matches
(defmacro case (key &rest clauses)
  (let ((k (gensym)))
    (labels ((test (what)
               (cond ((or (eq what t) (eq what 'otherwise)) t)
                     ((listp what) `(or ,@(mapcar (lambda (w) `(eql ,k ',w)) what)))
                     (t `(eql ,k ',what)))))
      `(let ((,k ,key))
         (cond ,@(mapcar (lambda (c) `(,(test (car c)) ,@(or (cdr c) '(nil)))) clauses))))))

;;; As case, but it is an error if nothing matches.
;;;
;;;     key      what to compare
;;;     clauses  as for case
(defmacro ecase (key &rest clauses)
  (let ((k (gensym)))
    `(let ((,k ,key)) (case ,k ,@clauses (t (error "ecase : nothing matches" ,k))))))

;;; Do the body for each element of a list. return leaves it early.
;;;
;;;     variable  is each element in turn
;;;     list      the list
;;;     result    what the value is to be, NIL if not given
;;;     body      what to do
(defmacro dolist ((variable list &optional result) &rest body)
  (let ((l (gensym)))
    `(block nil
       (let ((,l ,list))
         (%while ,l
           (let ((,variable (car ,l))) ,@body)
           (setq ,l (cdr ,l)))
         ,result))))

;;; Do the body a number of times, counting from 0. return leaves it early.
;;;
;;;     variable  the count, from 0 to one less than count
;;;     count     how many times
;;;     result    what the value is to be, NIL if not given
;;;     body      what to do
(defmacro dotimes ((variable count &optional result) &rest body)
  (let ((i (gensym)) (n (gensym)))
    `(block nil
       (let ((,i 0) (,n ,count))
         (%while (< ,i ,n)
           (let ((,variable ,i)) ,@body)
           (setq ,i (+ ,i 1)))
         (let ((,variable ,i)) ,result)))))

;;; Give names to the several values that a form returns. Missing ones are NIL, and there may be more than are
;;; named.
;;;
;;;     variables  the names
;;;     form       what returns the values
;;;     body       what is done with them
(defmacro multiple-value-bind (variables form &rest body)
  (let ((ignored (gensym)))
    `(multiple-value-call (lambda (&optional ,@variables &rest ,ignored) ,@body) ,form)))

;;; Take a list apart by a pattern that is like a function's parameters, with &optional, &key and lists inside it.
;;;
;;;     pattern  the names, in the shape of the list
;;;     form     what gives the list
;;;     body     what is done with them
(defmacro destructuring-bind (pattern form &rest body)
  `(apply (lambda ,pattern ,@body) ,form))

;;; setf. A place is a variable, a macro, or something whose name has a %setf function, which is given
;;; the arguments and then the value.

;;; Say how setf changes a place.
;;;
;;;     name    the function that reads the place, such as car
;;;     setter  the function that changes it. It is given name's arguments, and then the new value, which it must
;;;             return
(defmacro defsetf (name setter) `(%put ',name '%setf ',setter))

(defsetf car %set-car)

(defsetf cdr %set-cdr)

(defsetf get %put)

(defsetf gethash %puthash)

(defsetf aref %aset)

(defsetf svref %aset)

(defsetf cadr %set-cadr)

(defsetf cddr %set-cddr)

;;; What setf does for car.
;;;
;;;     c        a cons
;;;     v        the new car
;;;     Returns  v, where rplaca returns the cons
(defun %set-car (c v) (rplaca c v) v)

;;; What setf does for cdr.
;;;
;;;     c        a cons
;;;     v        the new cdr
;;;     Returns  v
(defun %set-cdr (c v) (rplacd c v) v)

;;; What setf does for cadr.
;;;
;;;     c        a list
;;;     v        its new second element
;;;     Returns  v
(defun %set-cadr (c v) (rplaca (cdr c) v) v)

;;; What setf does for cddr.
;;;
;;;     c        a list
;;;     v        what is to come after its second element
;;;     Returns  v
(defun %set-cddr (c v) (rplacd (cdr c) v) v)

;;; Change places : (setf (car x) 5). A place is a variable, or something that defsetf or defstruct has said how
;;; to change, or a macro that becomes one.
;;;
;;;     pairs    a place, its new value, another place, and so on
;;;     Returns  the last value
(defmacro setf (&rest pairs)
  (labels ((one (place value)
             (cond ((symbolp place) `(setq ,place ,value))
                   ((get (car place) '%setf) `(,(get (car place) '%setf) ,@(cdr place) ,value))
                   ((get (car place) '%setf-function) `(,(get (car place) '%setf-function) ,value ,@(cdr place)))
                   ((macro-function (car place)) (one (macroexpand-1 place) value))
                   (t (error "setf can't change" place))))
           (all (l) (if l (cons (one (car l) (cadr l)) (all (cddr l))) nil)))
    (if (cddr pairs) (cons 'progn (all pairs)) (one (car pairs) (cadr pairs)))))

;;; These work out the place twice, so it must have no side effects. runtime/library.lisp has better ones.

;;; Add to a place.
;;;
;;;     place    what setf can change
;;;     by       how much, 1 if not given
;;;     Returns  the new value
(defmacro incf (place &optional (by 1)) `(setf ,place (+ ,place ,by)))

;;; Subtract from a place.
;;;
;;;     place    what setf can change
;;;     by       how much, 1 if not given
;;;     Returns  the new value
(defmacro decf (place &optional (by 1)) `(setf ,place (- ,place ,by)))

;;; Put something on the front of the list that is in a place.
;;;
;;;     value    the new first element
;;;     place    what setf can change
;;;     Returns  the new list
(defmacro push (value place) `(setf ,place (cons ,value ,place)))

;;; Take the first element off the list that is in a place.
;;;
;;;     place    what setf can change
;;;     Returns  the element
(defmacro pop (place) `(prog1 (car ,place) (setf ,place (cdr ,place))))

;;; One more.
;;;
;;;     n  a number
(defun 1+ (n) (+ n 1))

;;; One less.
;;;
;;;     n  a number
(defun 1- (n) (- n 1))

;;; Are two numbers different ?
;;;
;;;     a  a number
;;;     b  another
(defun /= (a b) (not (= a b)))

;;; Is it 0 ?
;;;
;;;     n  a number
(defun zerop (n) (= n 0))

;;; The largest of some numbers.
;;;
;;;     a     a number
;;;     more  the others
(defun max (a &rest more) (dolist (b more a) (when (> b a) (setq a b))))

;;; The smallest of some numbers.
;;;
;;;     a     a number
;;;     more  the others
(defun min (a &rest more) (dolist (b more a) (when (< b a) (setq a b))))

;;; A list without its first n elements.
;;;
;;;     n  how many to leave out
;;;     l  the list
(defun nthcdr (n l) (%while (> n 0) (setq l (cdr l)) (setq n (- n 1))) l)

;;; One element of a list, or NIL if it isn't that long.
;;;
;;;     n  which, from 0
;;;     l  the list
(defun nth (n l) (car (nthcdr n l)))

;;; The last cons of a list, not the last element. (car (last l)) is that.
;;;
;;;     l  the list
(defun last (l) (%while (consp (cdr l)) (setq l (cdr l))) l)

;;; Look for something in a list.
;;;
;;;     x        what to look for
;;;     l        the list
;;;     test     how to compare, eql if not given
;;;     Returns  the rest of the list, starting with x, or NIL
(defun member (x l &key (test #'eql))
  (%while (and l (not (funcall test x (car l)))) (setq l (cdr l)))
  l)

;;; Find a pair by its car, in a list of pairs.
;;;
;;;     x        what to look for
;;;     l        the pairs. A NIL among them is passed over
;;;     test     how to compare, eql if not given
;;;     Returns  the pair, or NIL
(defun assoc (x l &key (test #'eql))
  (dolist (pair l nil) (when (and pair (funcall test x (car pair))) (return pair))))

;;; Where something is in a list. This is the compiler's. The library's, which takes any sequence, replaces it.
;;;
;;;     x        what to look for
;;;     l        the list
;;;     test     how to compare, eql if not given
;;;     Returns  its number, from 0, or NIL
(defun position (x l &key (test #'eql))
  (let ((i 0)) (dolist (y l nil) (when (funcall test x y) (return i)) (setq i (+ i 1)))))

;;; The elements of a list for which something is false. The library's, which takes any sequence, replaces it.
;;;
;;;     f  the function to ask
;;;     l  the list, which isn't changed
(defun remove-if (f l)
  (let ((r nil)) (dolist (x l (nreverse r)) (unless (funcall f x) (push x r)))))

;;; The elements of a list for which something is true. The library's, which takes any sequence, replaces it.
;;;
;;;     f  the function to ask
;;;     l  the list, which isn't changed
(defun remove-if-not (f l) (remove-if (lambda (x) (not (funcall f x))) l))

;;; Call a function with each element of a list, for what it does and not for its value.
;;;
;;;     f        the function
;;;     l        the list
;;;     Returns  the same list
(defun mapc (f l) (dolist (x l l) (funcall f x)))

;;; Call a function that returns lists with each element of a list, and join the results.
;;;
;;;     f  the function
;;;     l  the list
(defun mapcan (f l) (apply #'append (mapcar f l)))

;;; What defstruct (runtime/structures.lisp) needs when it is expanded

;;; Make a symbol from parts, as defstruct does to get make-point from point.
;;;
;;;     parts    strings, symbols and numbers
;;;     Returns  the symbol, in the present package
(defun %name (&rest parts) (intern (apply #'%concatenate parts)))

;;; Record a structure's type, on its name's property list.
;;;
;;;     name     the type
;;;     parent   the type that it includes, or NIL
;;;     slots    all of its slots, as (name default)
;;;     Returns  the name
(defun %structure-type (name parent slots)
  (setf (get name '%parent) parent) (setf (get name '%slots) slots) (setf (get name '%is-structure) t) name)

;;; The symbol whose function changes a place, for (defun (setf name) ...), which is given the new value first.
;;;
;;;     name  the function that reads it
(defun %setf-symbol (name)
  (or (get name '%setf-function) (setf (get name '%setf-function) (%name "%SETF-" name))))

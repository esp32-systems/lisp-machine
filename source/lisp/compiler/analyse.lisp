;;; *******************************************************************************************
;;;
;;;     Name :      analyse.lisp
;;;     Purpose :   The compiler's first half : a form becomes a tree in which every name is known.
;;;     Date :      27th December 2026
;;;     Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
;;;
;;; *******************************************************************************************
;;;
;;;     A node is a list. These are all there are :
;;;
;;;     (const value)  (local var)  (set-local var node)  (global symbol)  (set-global symbol node)
;;;     (function symbol)  (if test yes no)  (progn node ...)  (let (var ...) (node ...) body)
;;;     (bind (symbol ...) (node ...) body)         special variables, bound while the body runs
;;;     (call symbol node ...)  (funcall node node ...)  (lambda fn)  (while test body)
;;;     (labels (var ...) (fn ...) body)            local functions, that can see each other
;;;     (block blk body)  (return blk node)
;;;     (tagbody blk ((label node ...) ...))  (go blk label)
;;;     (catch tag body)  (unwind-protect node node)  (values-call node node ...)  (values-prog1 node node)
;;;
;;;     A var that a closure uses and that something changes is kept in a cell of its own, so that they
;;;     share it. That is only known once the whole function has been seen, so the second half asks.

;;; Define a record : a vector whose elements have names. The compiler uses these as defstruct isn't there yet
;;; when it is first run. It makes make-<name>, which takes every field in order, and <name>-<field>, which setf
;;; can change.
;;;
;;;     name    its name
;;;     fields  their names
(defmacro defrecord (name &rest fields)
  (let ((n -1))
    `(progn
       (defun ,(intern (%concatenate "MAKE-" (symbol-name name))) ,fields (vector ,@fields))
       ,@(mapcan (lambda (f)
                   (let ((get (intern (%concatenate (symbol-name name) "-" (symbol-name f))))
                         (set (intern (%concatenate "%SET-" (symbol-name name) "-" (symbol-name f)))))
                     (incf n)
                     `((defun ,get (r) (svref r ,n))
                       (defun ,set (r v) (%aset r ,n v))
                       (defsetf ,get ,set))))
                 fields))))

;;; A variable. fn is the function that it belongs to, captured is T if a function inside that one uses it,
;;; assigned is T if setq changes it, and slot is its place in the frame, which the second half fills in.
(defrecord var name fn captured assigned slot)

;;; A function. outer is the one that it is inside. The parameters are vars, and optional and keys have (var
;;; default given-var), the keys with the keyword in front. any-keys is T if there are keys, and all if any will
;;; do. body is a node. closed is the variables of outer functions that it uses. code is filled in by the second
;;; half.
(defrecord fn name outer required optional rest keys any-keys body closed code)

;;; A block or a tagbody. escapes is T if something leaves it from another function, and then var holds the tag
;;; that is thrown to. label and slot are the second half's.
(defrecord blk name fn escapes var label slot)

;;; Has a variable to be in a cell of its own ? It has if it is both shared with an inner function and changed.
;;;
;;;     v  the var
(defun var-boxed (v) (and (var-captured v) (var-assigned v)))

;;; The scope is a list of (kind name what) : variable, function, macro, symbol-macro, block or tag.

;;; The function being analysed.
(defvar *fn* nil)

;;; Make a variable of the present function.
;;;
;;;     name     its symbol
;;;     Returns  the var
(defun new-var (name) (make-var name *fn* nil nil nil))

;;; Look for a name in the scope. The scope is a list of (kind name what), the innermost first, and the kinds are
;;; variable, function, macro, block and tag.
;;;
;;;     kind     which kind
;;;     name     the name
;;;     scope    the scope
;;;     Returns  what it is : a var, a macro's function or a blk. NIL if it isn't there
(defun look-up (kind name scope)
  (dolist (s scope nil)
    (when (and (eq (car s) kind) (eql (cadr s) name)) (return (caddr s)))))

;;; Something of an outer function is wanted. Every function on the way there has to be given it.

;;; Note that the present function uses a variable. If it is an outer function's, every function on the way there
;;; has to be given it as well.
;;;
;;;     v        the var
;;;     Returns  the var
(defun capture (v)
  (unless (eq (var-fn v) *fn*)
    (setf (var-captured v) t)
    (let ((f *fn*))
      (while (not (eq f (var-fn v)))
        (unless (member v (fn-closed f)) (setf (fn-closed f) (append (fn-closed f) (list v))))
        (setq f (fn-outer f)))))
  v)

;;; Analyse forms that are done one after another. Declarations are left out.
;;;
;;;     forms    the forms
;;;     scope    the scope
;;;     Returns  one node
(defun analyse-body (forms scope)
  (let ((nodes (mapcar (lambda (f) (analyse f scope))
                       (remove-if (lambda (f) (and (consp f) (eq (car f) 'declare))) forms))))
    (cond ((null nodes) '(const nil))
          ((null (cdr nodes)) (car nodes))
          (t (cons 'progn nodes)))))

;;; Analyse several forms.
;;;
;;;     forms    the forms
;;;     scope    the scope
;;;     Returns  a list of nodes
(defun analyse-all (forms scope) (mapcar (lambda (f) (analyse f scope)) forms))

;;; Is a symbol its own value ? NIL, T and keywords are.
;;;
;;;     s  the symbol
(defun constant-symbol (s) (or (null s) (eq s t) (keywordp s)))

;;; Turn a form into a node. What a list means is tried in this order : a call of a lambda, a local function, a
;;; local macro, a special form, a macro, and an ordinary call.
;;;
;;;     x        the form
;;;     scope    the scope
;;;     Returns  the node
(defun analyse (x scope)
  (cond ((symbolp x) (analyse-symbol x scope))
        ((atom x) (list 'const x))
        ((consp (car x))
         (if (eq (caar x) 'lambda)
             (list* 'funcall (analyse (car x) scope) (analyse-all (cdr x) scope))
             (error "that can't be called" x)))
        ((look-up 'function (car x) scope)
         (list* 'funcall (list 'local (capture (look-up 'function (car x) scope))) (analyse-all (cdr x) scope)))
        ((look-up 'macro (car x) scope)
         (analyse (apply (look-up 'macro (car x) scope) (cdr x)) scope))
        ((get (car x) 'analyser) (funcall (get (car x) 'analyser) x scope))
        ((macro-function (car x)) (analyse (macroexpand-1 x) scope))
        (t (list* 'call (car x) (analyse-all (cdr x) scope)))))

;;; Turn a symbol that is used as a value into a node.
;;;
;;;     x        the symbol
;;;     scope    the scope
;;;     Returns  a const, local or global node
(defun analyse-symbol (x scope)
  (if (constant-symbol x)
      (list 'const x)
      (let ((v (and (not (special-variable-p x)) (look-up 'variable x scope))))
        (cond ((consp v) (analyse (cdr v) scope))       ; from symbol-macrolet
              (v (list 'local (capture v)))
              (t (list 'global x))))))

;;; Say how a special form becomes a node. It goes on the name's property list.
;;;
;;;     name   the special form
;;;     x      a name for the whole form
;;;     scope  a name for the scope
;;;     body   returns the node
(defmacro define-analyser (name (x scope) &rest body)
  `(setf (get ',name 'analyser) (lambda (,x ,scope) ,@body)))

;;; (quote x) : x itself, not its value.
(define-analyser quote (x scope) (list 'const (cadr x)))

;;; (progn form ...) : one after another, with the value of the last.
(define-analyser progn (x scope) (analyse-body (cdr x) scope))

;;; (declare ...), where a body doesn't take it out : nothing.
(define-analyser declare (x scope) '(const nil))

;;; (the type form) : the form. The type isn't checked.
(define-analyser the (x scope) (analyse (caddr x) scope))

;;; (if test yes no). If the test is a constant, only the half that is used is compiled.
(define-analyser if (x scope)
  (let ((test (analyse (cadr x) scope)))
    (if (eq (car test) 'const)
        (analyse (if (cadr test) (caddr x) (cadddr x)) scope)
        (list 'if test (analyse (caddr x) scope) (analyse (cadddr x) scope)))))

;;; (setq variable value ...). Each is a set-local or a set-global.
(define-analyser setq (x scope)
  (let ((nodes nil) (l (cdr x)))
    (while l
      (let* ((name (car l)) (v (and (not (special-variable-p name)) (look-up 'variable name scope)))
             (value (if (consp v) nil (analyse (cadr l) scope))))
        (when (constant-symbol name) (error "a constant can't be changed" name))
        (when (and v (atom v)) (setf (var-assigned v) t))
        (push (cond ((consp v) (analyse `(setf ,(cdr v) ,(cadr l)) scope))
                    (v (list 'set-local (capture v) value))
                    (t (list 'set-global name value)))
              nodes))
      (setq l (cddr l)))
    (cond ((null nodes) '(const nil))
          ((cdr nodes) (cons 'progn (nreverse nodes)))
          (t (car nodes)))))

;;; let. Special variables are bound inside the others, by which time every value has been worked out.

;;; The variable in one of let's bindings, which is a name or (name value).
;;;
;;;     b  the binding
(defun binding-name (b) (if (consp b) (car b) b))

;;; The form for its value, or NIL.
;;;
;;;     b  the binding
(defun binding-value (b) (if (consp b) (cadr b) nil))

;;; (let ((name value) ...) form ...). A special variable's value is first put in an ordinary one, and it is bound
;;; from there once every value has been worked out.
(define-analyser let (x scope)
  (let ((vars nil) (values nil) (specials nil) (saved nil) (inner scope))
    (dolist (b (cadr x))
      (let ((v (new-var (binding-name b))))
        (push v vars)
        (push (analyse (binding-value b) scope) values)
        (if (special-variable-p (binding-name b))
            (progn (push (binding-name b) specials) (push (list 'local v) saved))
            (push (list 'variable (binding-name b) v) inner))))
    (let ((body (if specials
                    (list 'bind (nreverse specials) (nreverse saved) (analyse-body (cddr x) inner))
                    (analyse-body (cddr x) inner))))
      (if vars (list 'let (nreverse vars) (nreverse values) body) body))))

;;; (let* ((name value) ...) form ...) : a let inside a let, so that each value can use the names before it.
(define-analyser let* (x scope)
  (let ((b (cadr x)))
    (if (cdr b)
        (analyse `(let (,(car b)) (let* ,(cdr b) ,@(cddr x))) scope)
        (analyse `(let ,b ,@(cddr x)) scope))))

;;; Functions. Each default is a node, worked out by the function itself, as it can use the parameters
;;; before it. A parameter that is a special variable, or a pattern, is given another name and then bound.

;;; Sort out a function's parameters.
;;;
;;;     parameters  the list, which can end in a dot and a name, for the rest
;;;     Returns     ((required ...) ((optional default given) ...) rest ((key default given) ...) any-keys)
(defun parameter-names (parameters)
  (let ((state nil) (required nil) (optional nil) (rest nil) (keys nil) (any nil))
    (while parameters
      (if (atom parameters)
          (progn (setq rest parameters) (setq parameters nil))
          (let ((p (pop parameters)))
            (cond ((eq p '&aux) (error "&aux isn't here"))
                  ((eq p '&allow-other-keys) (setq any 'all))
                  ((member p '(&optional &rest &body &key))
                   (setq state p) (when (and (eq p '&key) (not any)) (setq any t)))
                  ((null state) (push p required))
                  ((eq state '&optional) (push (if (consp p) p (list p)) optional))
                  ((eq state '&key) (push (if (consp p) p (list p)) keys))
                  (t (setq rest p))))))
    (list (nreverse required) (nreverse optional) rest (nreverse keys) any)))

;;; Analyse a whole function. A parameter that is a special variable, or a pattern, is given a name that nobody
;;; can type, and the body is wrapped in what binds the real one. Inside it, plain makes the variable for a
;;; parameter, and with-default one that has a default.
;;;
;;;     name        its name, or NIL
;;;     parameters  its parameters
;;;     body        its forms
;;;     scope       the scope that it is in
;;;     Returns     the fn, without its code
(defun analyse-function (name parameters body scope)
  (destructuring-bind (required optional rest keys any) (parameter-names parameters)
    (let* ((outer *fn*) (*fn* (make-fn name outer nil nil nil nil any nil nil nil)) (inner scope) (wrap nil))
      (labels ((plain (p)                               ; a variable for a parameter
                 (cond ((consp p)
                        (let ((g (gensym))) (push (list 'pattern p g) wrap) (plain g)))
                       ((special-variable-p p)
                        (let ((g (gensym))) (push (list 'special p g) wrap) (plain g)))
                       (t (let ((v (new-var p))) (push (list 'variable p v) inner) v))))
               (with-default (p)                        ; (var default given-var)
                 (let ((default (analyse (cadr p) inner)))
                   (let* ((v (plain (car p))) (given (if (cddr p) (plain (caddr p)) nil)))
                     (list v default given)))))
        (setf (fn-required *fn*) (mapcar #'plain required))
        (setf (fn-optional *fn*) (mapcar #'with-default optional))
        (when rest (setf (fn-rest *fn*) (plain rest)))
        (setf (fn-keys *fn*)
              (mapcar (lambda (k) (cons (intern (%concatenate ":" (symbol-name (car k)))) (with-default k))) keys))
        (dolist (w wrap)
          (setq body (list (if (eq (car w) 'special)
                               `(let ((,(cadr w) ,(caddr w))) ,@body)
                               `(destructuring-bind ,(cadr w) ,(caddr w) ,@body)))))
        (setf (fn-body *fn*) (analyse-body body inner))
        *fn*))))

;;; (lambda (parameter ...) form ...).
(define-analyser lambda (x scope) (list 'lambda (analyse-function nil (cadr x) (cddr x) scope)))

;;; (function f), which is typed #'f : a local function, a lambda, or a symbol's function.
(define-analyser function (x scope)
  (let ((f (cadr x)))
    (cond ((consp f) (analyse f scope))
          ((look-up 'function f scope) (list 'local (capture (look-up 'function f scope))))
          (t (list 'function f)))))

;;; Analyse the functions of a flet or labels. Each has a block of its own name, for return-from.
;;;
;;;     x               the whole form
;;;     scope           the scope outside it
;;;     function-scope  the scope that the functions see
;;;     vars            the variables that hold them
;;;     Returns         a list of fns
(defun local-functions (x scope function-scope vars)
  (mapcar (lambda (d) (analyse-function (car d) (cadr d) `((block ,(car d) ,@(cddr d))) function-scope)) (cadr x)))

;;; Add local functions to a scope.
;;;
;;;     x      the flet or labels form
;;;     vars   the variables that hold them
;;;     scope  the scope outside it
(defun function-scope (x vars scope)
  (append (mapcar (lambda (d v) (list 'function (car d) v)) (cadr x) vars) scope))

;;; (flet ((name (parameter ...) form ...) ...) form ...). The functions don't see each other, so this is a let of
;;; lambdas.
(define-analyser flet (x scope)
  (let* ((vars (mapcar (lambda (d) (new-var (car d))) (cadr x)))
         (fns (local-functions x scope scope vars)))
    (list 'let vars (mapcar (lambda (f) (list 'lambda f)) fns) (analyse-body (cddr x) (function-scope x vars scope)))))

;;; (labels ((name (parameter ...) form ...) ...) form ...). The functions see each other, and themselves.
(define-analyser labels (x scope)
  (let* ((vars (mapcar (lambda (d) (new-var (car d))) (cadr x))) (inner (function-scope x vars scope))
         (fns (local-functions x scope inner vars)))
    (list 'labels vars fns (analyse-body (cddr x) inner))))

;;; (macrolet ((name (parameter ...) form ...) ...) form ...) : macros for the body only.
(define-analyser macrolet (x scope)
  (dolist (m (cadr x))
    (push (list 'macro (car m) (eval `(lambda ,(cadr m) ,@(cddr m)))) scope))
  (analyse-body (cddr x) scope))

;;; (symbol-macrolet ((name form) ...) form ...) : names that stand for forms. In the scope one is a variable that is (macro . form).
(define-analyser symbol-macrolet (x scope)
  (dolist (m (cadr x)) (push (list 'variable (car m) (cons 'macro (cadr m))) scope))
  (analyse-body (cddr x) scope))

;;; Loops and ways out. Leaving a block from the function that it is in is a jump. From a function inside
;;; that it is a throw, so the block then has a tag in a variable, which the function captures.

;;; (%while test form ...) : the only loop that the compiler knows.
(define-analyser %while (x scope) (list 'while (analyse (cadr x) scope) (analyse-body (cddr x) scope)))

;;; Make a blk of the present function.
;;;
;;;     name  its name, or NIL for a tagbody
(defun new-block (name) (make-blk name *fn* nil (new-var name) nil nil))

;;; Note that something leaves a block. If that is from another function, the block needs a tag, and this function
;;; needs the variable that it is in.
;;;
;;;     b  the blk
(defun leave-block (b)
  (unless (eq (blk-fn b) *fn*)
    (setf (blk-escapes b) t)
    (capture (blk-var b))))

;;; (block name form ...) : what return-from leaves.
(define-analyser block (x scope)
  (let ((b (new-block (cadr x))))
    (list 'block b (analyse-body (cddr x) (cons (list 'block (cadr x) b) scope)))))

;;; (return-from name value).
(define-analyser return-from (x scope)
  (let ((b (or (look-up 'block (cadr x) scope) (error "there is no block called" (cadr x)))))
    (leave-block b)
    (list 'return b (analyse (caddr x) scope))))

;;; (tagbody tag form ... tag form ...). It becomes parts, each with the tag that it follows. The first has none.
(define-analyser tagbody (x scope)
  (let ((b (new-block nil)) (parts nil) (part (list nil)))
    (dolist (f (cdr x))
      (if (atom f) (setq scope (cons (list 'tag f b) scope))))
    (dolist (f (cdr x))
      (if (atom f)
          (progn (push (nreverse part) parts) (setq part (list f)))
          (push (analyse f scope) part)))
    (push (nreverse part) parts)
    (list 'tagbody b (nreverse parts))))

;;; (go tag).
(define-analyser go (x scope)
  (let ((b (or (look-up 'tag (cadr x) scope) (error "there is no tag called" (cadr x)))))
    (leave-block b)
    (list 'go b (cadr x))))

;;; (catch tag form ...).
(define-analyser catch (x scope) (list 'catch (analyse (cadr x) scope) (analyse-body (cddr x) scope)))

;;; (unwind-protect form clean-up ...) : the clean up is done however the form is left.
(define-analyser unwind-protect (x scope)
  (list 'unwind-protect (analyse (cadr x) scope) (analyse-body (cddr x) scope)))

;;; (multiple-value-call function form ...) : call it with all the values of every form.
(define-analyser multiple-value-call (x scope)
  (list* 'values-call (analyse (cadr x) scope) (analyse-all (cddr x) scope)))

;;; (multiple-value-prog1 form other ...) : return all the values of the first.
(define-analyser multiple-value-prog1 (x scope)
  (list 'values-prog1 (analyse (cadr x) scope) (analyse-body (cddr x) scope)))

;;; (funcall function argument ...), which is compiled without calling funcall.
(define-analyser funcall (x scope) (list* 'funcall (analyse-all (cdr x) scope)))

;;; What ` becomes when it is read. It is expanded here.
(define-analyser quasiquote (x scope) (analyse (expand-quasiquote (cadr x) 1) scope))

;;; Make the form that builds a ` pattern, from list, append and cons.
;;;
;;;     x        the pattern
;;;     depth    how many `s it is inside, from 1. A , belongs to the innermost
;;;     Returns  the form
(defun expand-quasiquote (x depth)
  (cond ((symbolp x) (list 'quote x))
        ((atom x) x)
        ((eq (car x) 'unquote)
         (if (= depth 1) (cadr x) (list 'list ''unquote (expand-quasiquote (cadr x) (- depth 1)))))
        ((eq (car x) 'quasiquote) (list 'list ''quasiquote (expand-quasiquote (cadr x) (+ depth 1))))
        ((and (consp (car x)) (eq (caar x) 'unquote-splicing) (= depth 1))
         (if (cdr x) (list 'append (cadar x) (expand-quasiquote (cdr x) depth)) (cadar x)))
        (t (list 'cons (expand-quasiquote (car x) depth) (expand-quasiquote (cdr x) depth)))))

;;; A tree that can be read, for tests and for looking at.

;;; Make a tree that can be read, for tests and for looking at.
;;;
;;;     n  a node, or a record from inside one
(defun describe-node (n)
  (cond ((atom n) (cond ((and (vectorp n) (= (length n) 5))
                         (intern (%concatenate (if (var-boxed n) "BOXED-" "") (var-name n))))
                        ((and (vectorp n) (= (length n) 6)) (list 'blk (blk-name n) (if (blk-escapes n) 'escapes 'stays)))
                        ((vectorp n)
                         (list 'fn (mapcar #'describe-node (fn-required n)) (mapcar #'describe-node (fn-optional n))
                               (describe-node (fn-rest n)) (mapcar #'describe-node (fn-keys n))
                               'closes (mapcar #'describe-node (fn-closed n)) (describe-node (fn-body n))))
                        (t n)))
        ((eq (car n) 'const) n)
        (t (cons (describe-node (car n)) (describe-node (cdr n))))))

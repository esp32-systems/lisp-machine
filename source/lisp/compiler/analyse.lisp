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

(defmacro defrecord (name &rest fields)                 ; a vector with names : (make-<name> field ...)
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

(defrecord var name fn captured assigned slot)          ; fn is the one whose variable it is
(defrecord fn name outer required optional rest keys any-keys body closed code)
(defrecord blk name fn escapes var label slot)          ; var holds the tag, if something leaves it from another function

(defun var-boxed (v) (and (var-captured v) (var-assigned v)))

;;; The scope is a list of (kind name what) : variable, function, macro, symbol-macro, block or tag.

(defvar *fn* nil)                                       ; the function being analysed

(defun new-var (name) (make-var name *fn* nil nil nil))

(defun look-up (kind name scope)
  (dolist (s scope nil)
    (when (and (eq (car s) kind) (eql (cadr s) name)) (return (caddr s)))))

;;; Something of an outer function is wanted. Every function on the way there has to be given it.

(defun capture (v)
  (unless (eq (var-fn v) *fn*)
    (setf (var-captured v) t)
    (let ((f *fn*))
      (while (not (eq f (var-fn v)))
        (unless (member v (fn-closed f)) (setf (fn-closed f) (append (fn-closed f) (list v))))
        (setq f (fn-outer f)))))
  v)

(defun analyse-body (forms scope)
  (let ((nodes (mapcar (lambda (f) (analyse f scope))
                       (remove-if (lambda (f) (and (consp f) (eq (car f) 'declare))) forms))))
    (cond ((null nodes) '(const nil))
          ((null (cdr nodes)) (car nodes))
          (t (cons 'progn nodes)))))

(defun analyse-all (forms scope) (mapcar (lambda (f) (analyse f scope)) forms))

(defun constant-symbol (s) (or (null s) (eq s t) (keywordp s)))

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

(defun analyse-symbol (x scope)
  (if (constant-symbol x)
      (list 'const x)
      (let ((v (and (not (special-variable-p x)) (look-up 'variable x scope))))
        (if v (list 'local (capture v)) (list 'global x)))))

(defmacro define-analyser (name (x scope) &rest body)
  `(setf (get ',name 'analyser) (lambda (,x ,scope) ,@body)))

(define-analyser quote (x scope) (list 'const (cadr x)))
(define-analyser progn (x scope) (analyse-body (cdr x) scope))
(define-analyser declare (x scope) '(const nil))
(define-analyser the (x scope) (analyse (caddr x) scope))
(define-analyser if (x scope)
  (let ((test (analyse (cadr x) scope)))
    (if (eq (car test) 'const)
        (analyse (if (cadr test) (caddr x) (cadddr x)) scope)
        (list 'if test (analyse (caddr x) scope) (analyse (cadddr x) scope)))))

(define-analyser setq (x scope)
  (let ((nodes nil) (l (cdr x)))
    (while l
      (let* ((name (car l)) (v (and (not (special-variable-p name)) (look-up 'variable name scope)))
             (value (analyse (cadr l) scope)))
        (when (constant-symbol name) (error "a constant can't be changed" name))
        (when v (setf (var-assigned v) t))
        (push (if v (list 'set-local (capture v) value) (list 'set-global name value)) nodes))
      (setq l (cddr l)))
    (cond ((null nodes) '(const nil))
          ((cdr nodes) (cons 'progn (nreverse nodes)))
          (t (car nodes)))))

;;; let. Special variables are bound inside the others, by which time every value has been worked out.

(defun binding-name (b) (if (consp b) (car b) b))
(defun binding-value (b) (if (consp b) (cadr b) nil))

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

(define-analyser let* (x scope)
  (let ((b (cadr x)))
    (if (cdr b)
        (analyse `(let (,(car b)) (let* ,(cdr b) ,@(cddr x))) scope)
        (analyse `(let ,b ,@(cddr x)) scope))))

;;; Functions. Each default is a node, worked out by the function itself, as it can use the parameters
;;; before it. A parameter that is a special variable, or a pattern, is given another name and then bound.

(defun parameter-names (parameters)                     ; ((required ...) (optional ...) rest (key ...) keys-given)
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

(define-analyser lambda (x scope) (list 'lambda (analyse-function nil (cadr x) (cddr x) scope)))

(define-analyser function (x scope)
  (let ((f (cadr x)))
    (cond ((consp f) (analyse f scope))
          ((look-up 'function f scope) (list 'local (capture (look-up 'function f scope))))
          (t (list 'function f)))))

(defun local-functions (x scope function-scope vars)    ; the functions of a flet or labels
  (mapcar (lambda (d) (analyse-function (car d) (cadr d) `((block ,(car d) ,@(cddr d))) function-scope)) (cadr x)))

(defun function-scope (x vars scope)
  (append (mapcar (lambda (d v) (list 'function (car d) v)) (cadr x) vars) scope))

(define-analyser flet (x scope)
  (let* ((vars (mapcar (lambda (d) (new-var (car d))) (cadr x)))
         (fns (local-functions x scope scope vars)))
    (list 'let vars (mapcar (lambda (f) (list 'lambda f)) fns) (analyse-body (cddr x) (function-scope x vars scope)))))

(define-analyser labels (x scope)
  (let* ((vars (mapcar (lambda (d) (new-var (car d))) (cadr x))) (inner (function-scope x vars scope))
         (fns (local-functions x scope inner vars)))
    (list 'labels vars fns (analyse-body (cddr x) inner))))

(define-analyser macrolet (x scope)
  (dolist (m (cadr x))
    (push (list 'macro (car m) (eval `(lambda ,(cadr m) ,@(cddr m)))) scope))
  (analyse-body (cddr x) scope))

;;; Loops and ways out. Leaving a block from the function that it is in is a jump. From a function inside
;;; that it is a throw, so the block then has a tag in a variable, which the function captures.

(define-analyser %while (x scope) (list 'while (analyse (cadr x) scope) (analyse-body (cddr x) scope)))

(defun new-block (name) (make-blk name *fn* nil (new-var name) nil nil))

(defun leave-block (b)
  (unless (eq (blk-fn b) *fn*)
    (setf (blk-escapes b) t)
    (capture (blk-var b))))

(define-analyser block (x scope)
  (let ((b (new-block (cadr x))))
    (list 'block b (analyse-body (cddr x) (cons (list 'block (cadr x) b) scope)))))

(define-analyser return-from (x scope)
  (let ((b (or (look-up 'block (cadr x) scope) (error "there is no block called" (cadr x)))))
    (leave-block b)
    (list 'return b (analyse (caddr x) scope))))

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

(define-analyser go (x scope)
  (let ((b (or (look-up 'tag (cadr x) scope) (error "there is no tag called" (cadr x)))))
    (leave-block b)
    (list 'go b (cadr x))))

(define-analyser catch (x scope) (list 'catch (analyse (cadr x) scope) (analyse-body (cddr x) scope)))
(define-analyser unwind-protect (x scope)
  (list 'unwind-protect (analyse (cadr x) scope) (analyse-body (cddr x) scope)))
(define-analyser multiple-value-call (x scope)
  (list* 'values-call (analyse (cadr x) scope) (analyse-all (cddr x) scope)))
(define-analyser multiple-value-prog1 (x scope)
  (list 'values-prog1 (analyse (cadr x) scope) (analyse-body (cddr x) scope)))
(define-analyser funcall (x scope) (list* 'funcall (analyse-all (cdr x) scope)))
(define-analyser quasiquote (x scope) (analyse (expand-quasiquote (cadr x) 1) scope))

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

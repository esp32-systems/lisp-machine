# Everything in the language

Made from the source by `source/scripts/languagedoc.py`, so don't change it by hand. [What is different from Common Lisp](compatibility.md) has the special forms, and the differences. Where there is no note, it does what the Common Lisp function of that name does.

## Functions

| | |
| --- | --- |
| `* &rest l` |  |
| `+ &rest l` |  |
| `- a &rest l` |  |
| `/ a &optional (b nil given)` | there are no fractions, so what isn't whole is a float |
| `/= a b` |  |
| `1+ n` |  |
| `1- n` |  |
| `abs n` |  |
| `acons k v l` |  |
| `adjoin x l &key (test #'eql)` |  |
| `alpha-char-p c` |  |
| `alphanumericp c` |  |
| `append &rest lists` |  |
| `apply f &rest arguments` |  |
| `aref a i` |  |
| `ash n by` |  |
| `assoc x l &key (test #'eql)` |  |
| `assoc-if f l` |  |
| `atom x` |  |
| `boundp s` |  |
| `butlast l &optional (n 1)` |  |
| `caar x` |  |
| `cadar x` |  |
| `cadddr x` |  |
| `caddr x` |  |
| `cadr x` |  |
| `car x` |  |
| `cdar x` |  |
| `cdddr x` |  |
| `cddr x` |  |
| `cdr x` |  |
| `ceiling a &optional (b 1)` |  |
| `char s i` |  |
| `char-code c` |  |
| `char-downcase c` |  |
| `char-equal a b` |  |
| `char-upcase c` |  |
| `char< a b` |  |
| `char= a &rest l` |  |
| `characterp x` |  |
| `clrhash h` |  |
| `code-char n` |  |
| `coerce x type` |  |
| `compile name &optional definition` | a lambda, to a function |
| `complement f` |  |
| `concatenate type &rest l` |  |
| `cons a b` |  |
| `consp x` |  |
| `constantly x` |  |
| `copy-list l` |  |
| `copy-seq s` |  |
| `copy-tree x` |  |
| `count item s &key (test #'eql) (key #'identity)` |  |
| `count-if f s &key (key #'identity)` |  |
| `delete item s &key (test #'eql) (key #'identity)` |  |
| `digit-char-p c &optional (base 10)` |  |
| `do-package* f package` |  |
| `elt s i` |  |
| `eq a b` |  |
| `eql a b` |  |
| `equal a b` |  |
| `equalp a b` | the same shape, and equal but for capitals |
| `error what &rest things` |  |
| `eval x` |  |
| `evenp n` |  |
| `every f s &rest more` |  |
| `export symbols &optional (package *package*)` |  |
| `expt base n` | a whole power |
| `fboundp s` |  |
| `fifth l` |  |
| `fill v x` |  |
| `find-package x` |  |
| `find-symbol name &optional (package *package*)` |  |
| `first x` |  |
| `floatp x` |  |
| `floor a &optional (b 1)` |  |
| `format to text &rest arguments` |  |
| `fourth x` |  |
| `funcall f &rest arguments` |  |
| `functionp x` |  |
| `gcd &optional (a 0) (b 0)` |  |
| `gensym &optional (prefix "G")` |  |
| `get s key &optional default` |  |
| `getf l key &optional default` |  |
| `gethash k h &optional default` |  |
| `hash-table-count h` |  |
| `hash-table-p x` |  |
| `identity x` |  |
| `import symbols &optional (package *package*)` |  |
| `integer-length n` |  |
| `integerp x` |  |
| `intern name &optional (package *package*)` |  |
| `intersection a b &key (test #'eql)` |  |
| `isqrt n` |  |
| `keywordp s` |  |
| `last l` |  |
| `lcm a b` |  |
| `length x` |  |
| `list &rest l` |  |
| `list* first &rest others` |  |
| `list-all-packages` |  |
| `list-length l` |  |
| `listp x` |  |
| `load name` | a form at a time, as in-package changes how the next is read |
| `logand &rest l` |  |
| `logbitp i n` |  |
| `logior &rest l` |  |
| `lognot n` |  |
| `logtest a b` |  |
| `logxor &rest l` |  |
| `lower-case-p c` |  |
| `macro-function s` |  |
| `macroexpand-1 x` |  |
| `make-array n &key initial-element` |  |
| `make-bytes n` |  |
| `make-hash-table &key test` |  |
| `make-list n &key initial-element` |  |
| `make-package* name nicknames` |  |
| `make-string n` |  |
| `map type f s &rest more` |  |
| `mapc f l` |  |
| `mapcan f l` |  |
| `mapcar f l &rest more` |  |
| `maphash f h` |  |
| `maplist f l` |  |
| `max a &rest more` |  |
| `member x l &key (test #'eql)` |  |
| `member-if f l` |  |
| `min a &rest more` |  |
| `minusp n` |  |
| `mod a b` |  |
| `nconc &rest lists` |  |
| `not x` |  |
| `notany f &rest s` |  |
| `notevery f &rest s` |  |
| `nreverse l` |  |
| `nth n l` |  |
| `nthcdr n l` |  |
| `null x` |  |
| `numberp x` |  |
| `oddp n` |  |
| `pairlis ks vs &optional l` |  |
| `parse-integer s &key (radix 10)` |  |
| `plusp n` |  |
| `position x l &key (test #'eql)` |  |
| `prin1 x` |  |
| `prin1-to-string x` |  |
| `princ x` |  |
| `princ-to-string x` |  |
| `print x` |  |
| `random n` | below n, which is a whole number |
| `rassoc x l &key (test #'eql)` |  |
| `read-file name` |  |
| `read-from-string s` |  |
| `read-line` | a line that is typed, without its end |
| `reduce f s &key (initial-value nil given) (key #'identity) from-end` |  |
| `rem a b` |  |
| `remhash k h` |  |
| `remove item s &key (test #'eql) (key #'identity)` |  |
| `remove-duplicates s &key (test #'eql)` |  |
| `remove-if f s &key (key #'identity)` |  |
| `remove-if-not f s &key (key #'identity)` |  |
| `report c` | a condition, as text |
| `rest x` |  |
| `reverse s` |  |
| `rplaca c v` |  |
| `rplacd c v` |  |
| `save-world &optional (name *world-file*)` | and the machine starts with it from then on |
| `search what in &key (start 0)` | a string in a string |
| `second x` |  |
| `set s v` |  |
| `set-difference a b &key (test #'eql)` |  |
| `shadow names &optional (package *package*)` |  |
| `signal c` |  |
| `signum n` |  |
| `some f s &rest more` |  |
| `sort s before &key (key #'identity)` | by merging, so equal things keep their order |
| `special-variable-p s` |  |
| `stable-sort s before &key (key #'identity)` |  |
| `string x` |  |
| `string-downcase s` |  |
| `string-equal a b` |  |
| `string-trim what s` |  |
| `string-upcase s` |  |
| `string< a b` |  |
| `string= a b` |  |
| `string> a b` |  |
| `stringp x` |  |
| `subseq s from &optional to` |  |
| `subst new old x` |  |
| `substitute new old s` |  |
| `svref a i` |  |
| `symbol-function s` |  |
| `symbol-name s` |  |
| `symbol-package s` |  |
| `symbol-plist s` |  |
| `symbol-value s` |  |
| `symbolp x` |  |
| `terpri` |  |
| `third x` |  |
| `throw tag value` |  |
| `truncate a &optional (b 1)` |  |
| `type-of x` |  |
| `typep x type` |  |
| `union a b &key (test #'eql)` |  |
| `upper-case-p c` |  |
| `use-package packages &optional (package *package*)` |  |
| `values &rest l` |  |
| `values-list l` |  |
| `vector &rest l` |  |
| `vectorp x` |  |
| `write-file name text` |  |
| `write-line s` |  |
| `write-string s` |  |
| `zerop n` |  |

## Macros

| | |
| --- | --- |
| `and &rest forms` |  |
| `assert test &rest ignored` |  |
| `case key &rest clauses` |  |
| `cond &rest clauses` |  |
| `decf place &optional (by 1)` |  |
| `declaim &rest what` | it is all advice, so it can be ignored |
| `defconstant name value` |  |
| `define-condition name parents slots &rest options` |  |
| `defmacro name parameters &rest body` |  |
| `defpackage name &rest options` |  |
| `defparameter name value` |  |
| `defsetf name setter` |  |
| `defstruct what &rest slots` |  |
| `defun name parameters &rest body` |  |
| `defvar name &optional (value nil given)` |  |
| `destructuring-bind pattern form &rest body` |  |
| `do variables (test &rest results) &rest body` |  |
| `do-symbols what &rest body` |  |
| `dolist (variable list &optional result) &rest body` |  |
| `dotimes (variable count &optional result) &rest body` |  |
| `ecase key &rest clauses` |  |
| `handler-bind bindings &rest body` |  |
| `handler-case form &rest clauses` |  |
| `ignore-errors &rest body` |  |
| `in-package name` |  |
| `incf place &optional (by 1)` |  |
| `loop &rest l` |  |
| `maphash-entries h` |  |
| `multiple-value-bind variables form &rest body` |  |
| `multiple-value-list form` |  |
| `multiple-value-setq names form` |  |
| `or &rest forms` |  |
| `pop place` |  |
| `prog1 first &rest body` |  |
| `prog2 a b &rest body` |  |
| `psetq &rest pairs` |  |
| `push x place` |  |
| `pushnew x place` |  |
| `return &optional value` |  |
| `setf &rest pairs` |  |
| `typecase x &rest clauses` |  |
| `unless test &rest body` |  |
| `when test &rest body` |  |
| `while test &rest body` |  |
| `with-output-to-string ignored &rest body` |  |

## Variables

| | |
| --- | --- |
| `*` | the last three values |
| `**` |  |
| `***` |  |
| `*at*` |  |
| `*change-system*` | T if the system's own functions can be defined again |
| `*character-names*` |  |
| `*column-zero*` |  |
| `*debugger*` | what to call with a condition that nothing handles |
| `*gensyms*` |  |
| `*handlers*` | (type . tag or function), the newest first |
| `*is-sealed*` |  |
| `*lisp-package*` |  |
| `*names*` | every symbol, by its name, with a : if it is a keyword |
| `*nil-properties*` |  |
| `*package*` | nil until packages.lisp starts them |
| `*packages*` |  |
| `*print-to*` | T for the screen, or characters collected, the last first |
| `*report-with*` | the library's, which knows about ~a and the rest |
| `*seed*` |  |
| `*syntax*` |  |
| `*text*` |  |
| `*world-file*` |  |

## Structures, and conditions

| | |
| --- | --- |
| `condition` |  |
| `end-of-text` | reading stopped in the middle of something |
| `error` |  |
| `kernel-error` |  |
| `package` | slots 1 to 5. setf doesn't know them while the first world is made |
| `simple-error` |  |
| `type-error` |  |

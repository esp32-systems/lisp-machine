# Everything in the language

Made from the comments in the source by `source/scripts/languagedoc.py`, so don't change it by hand. [What is different from Common Lisp](compatibility.md) has the special forms, and the differences.

## Functions

| | |
| --- | --- |
| `* &rest l` | Multiply. (\*) is 1. |
| `+ &rest l` | Add. (+) is 0. |
| `- a &rest l` | Subtract, or with one number change its sign. |
| `/ a &optional (b nil given)` | Divide. There are no fractions, so if two whole numbers don't go exactly the answer is a float. |
| `/= a b` | Are two numbers different ? |
| `1+ n` | One more. |
| `1- n` | One less. |
| `< a &rest l` | Is each less than the next ? |
| `<= a &rest l` | Is each no greater than the next ? |
| `= a &rest l` | Are they all equal ? 1 and 1.0 are. |
| `> a &rest l` | Is each greater than the next ? |
| `>= a &rest l` | Is each no less than the next ? |
| `abs n` | A number without its sign. |
| `acons k v l` | Put a pair on the front of a list of pairs, for assoc. |
| `acquire-lock x` | Wait for a lock, and take it. |
| `adjoin x l &key (test #'eql)` | Put something on the front of a list if it isn't in it. |
| `all-threads` | Every thread that hasn't ended, in a new list. |
| `alpha-char-p c` | Is it a letter, from A to Z ? |
| `alphanumericp c` | Is it a letter or a decimal digit ? |
| `append &rest lists` | Join lists together. All but the last are copied. **Returns** one list with all their elements. |
| `apply f &rest arguments` | Call a function with its arguments in a list. **Returns** whatever it returns. |
| `aref a i` | One element of a vector, string or bytes. |
| `ash n by` | Shift a whole number. Nothing is lost to the left. |
| `assoc x l &key (test #'eql)` | Find a pair by its car, in a list of pairs. **Returns** the pair, or NIL. |
| `assoc-if f l` | Find the first pair whose car something is true of. **Returns** the pair, or NIL. |
| `atom x` | Is it anything but a cons ? NIL is an atom, although it is a list too. **Returns** T if x isn't a cons. |
| `boundp s` | Has a special variable got a value ? |
| `butlast l &optional (n 1)` | A list without its last elements. |
| `caar x` | The car of the car. |
| `cadar x` | The second element of the first element. |
| `cadddr x` | The fourth element of a list. |
| `caddr x` | The third element of a list. |
| `cadr x` | The second element of a list : the car of the cdr. |
| `car x` | The first half of a cons, which is the first element of a list. |
| `cdar x` | The cdr of the car. |
| `cdddr x` | The list without its first three elements. |
| `cddr x` | The list without its first two elements. |
| `cdr x` | The second half of a cons, which is the rest of a list. |
| `ceiling a &optional (b 1)` | Divide whole numbers, and round up. **Returns** how many times it goes, and what is left over, which isn't positive if b is. |
| `char s i` | One character of a string. |
| `char-code c` | A character's number. **Returns** 0 to 255. |
| `char-downcase c` | A letter as a small one. Anything else is as it was. |
| `char-equal a b` | Are they the same but for capitals ? |
| `char-upcase c` | A letter as a capital. Anything else is as it was. |
| `char< a b` | Does one character come before another ? All the capitals come before the small letters. |
| `char= a &rest l` | Are characters all the same ? |
| `characterp x` | Is it a character ? |
| `class-of x` | The name of something's class. Common Lisp's returns the class itself. |
| `clrhash h` | Empty a hash table. **Returns** the table. |
| `code-char n` | The character with a number. |
| `coerce x type` | Turn something into another type. |
| `compile name &optional definition` | Compile a function. **Returns** the function. |
| `complement f` | Make a function that says the opposite. |
| `concatenate type &rest l` | Join sequences together. |
| `cons a b` | Make a cons. If b is a list, it is that list with a in front. |
| `consp x` | Is it a cons ? NIL isn't. |
| `constantly x` | Make a function that always returns the same thing, whatever it is given. |
| `copy-list l` | Copy a list. What is in it is shared. |
| `copy-seq s` | Copy a sequence. What is in it is shared. |
| `copy-tree x` | Copy a list, and the lists in it. |
| `count item s &key (test #'eql) (key #'identity)` | How many times something is in a sequence. |
| `count-if f s &key (key #'identity)` | How many elements something is true of. |
| `current-thread` | The thread that is running. |
| `delete item s &key (test #'eql) (key #'identity)` | The same as remove here. In Common Lisp it may spoil the sequence, so use only what it returns. |
| `destroy-thread x` | End a thread. Its unwind-protects aren't run. |
| `digit-char-p c &optional (base 10)` | Is it a digit ? **Returns** what it is worth, or NIL. |
| `do-package* f package` | Call a function with each of a package's own symbols. |
| `elt s i` | One element of any sequence. setf can change it. |
| `eq a b` | Are they the very same object ? Use it for symbols, and eql for numbers. |
| `eql a b` | Are they the same object, or the same number of the same type ? 1 and 1.0 aren't. This is what most functions compare with. |
| `equal a b` | Do they look the same ? Lists are compared element by element, and strings by their characters. |
| `equalp a b` | Are they the same shape, and equal but for capitals ? 1 and 1.0 are, and it looks inside vectors. |
| `error what &rest things` | Report an error. If nothing handles it, it goes to \*debugger\*, and if there is none Lisp ends. |
| `eval x` | Compile and run a form. A progn's forms are done one at a time, as the first may define a macro that the next uses. **Returns** its values. |
| `evenp n` | Is a whole number even ? |
| `every f s &rest more` | Is something true of every element ? It stops at the first that it isn't true of. **Returns** T or NIL. Common Lisp's returns the last value. |
| `export symbols &optional (package *package*)` | Let other packages use some symbols. **Returns** T. |
| `expt base n` | A number to a power. |
| `fboundp s` | Has a symbol got a function ? |
| `fifth l` | The fifth element of a list, or NIL if there isn't one. |
| `fill v x` | Put the same thing in every element. **Returns** v. |
| `find item s &key (test #'eql) (key #'identity) (start 0)` | Look for something in a sequence, and return it, or NIL. find-if asks a function instead. |
| `find-class name &optional (errorp t)` | Find a class. **Returns** the class. |
| `find-package x` | Find a package. **Returns** the package, or NIL. |
| `find-symbol name &optional (package *package*)` | Look for a name without making it. **Returns** the symbol, and :internal, :external or :inherited, or NIL twice if there isn't one. |
| `first x` | The first element of a list, or NIL if it is empty. The same as car. |
| `floatp x` | Is it a number with a point ? |
| `floor a &optional (b 1)` | Divide whole numbers, and round down. **Returns** how many times it goes, and what is left over. |
| `format to text &rest arguments` | Print text, with things filled in : ~a for people, ~s as typed, ~d a number, ~x ~b ~o in other bases, ~5,2f with a point, ~c a character, ~% a new line, ~{ ~} for each of a list, ~[ ~; ~] to choose, and ~p for a plural s. **Returns** NIL, or the string. |
| `fourth x` | The fourth element of a list, or NIL if there isn't one. |
| `funcall f &rest arguments` | Call a function that is a value. **Returns** whatever it returns. |
| `functionp x` | Is it a function ? A symbol that has one isn't. |
| `gcd &optional (a 0) (b 0)` | The largest whole number that divides both. |
| `gensym &optional (prefix "G")` | Make a symbol that can't be the same as any other, for a macro's own variables. |
| `get s key &optional default` | A property of a symbol. setf can change it. |
| `getf l key &optional default` | Find something in a list of the form (key value key value ...). |
| `gethash k h &optional default` | Look something up in a hash table. setf puts it there. **Returns** its value, and T if it was there. |
| `hash-table-count h` | How many things are in a hash table. |
| `hash-table-p x` | Is it a hash table ? |
| `identity x` | What it was given. |
| `import symbols &optional (package *package*)` | Make symbols of other packages a package's own. It is an error if it has another of the same name. **Returns** T. |
| `initialize-instance x &rest initargs` | Called by make-instance with a new instance, and the same arguments. An :after method is the usual way to add to it. |
| `integer-length n` | How many bits a whole number needs, without its sign. |
| `integerp x` | Is it a whole number, of any size ? |
| `intern name &optional (package *package*)` | Find the symbol with a name, or make it. |
| `intersection a b &key (test #'eql)` | What is in both lists. |
| `isqrt n` | The whole part of a square root, by Newton's method. |
| `join-thread x` | Wait for a thread to end. **Returns** what its function returned. |
| `keywordp s` | Is it a keyword, such as :test ? |
| `last l` | The last cons of a list, not the last element. (car (last l)) is that. |
| `lcm a b` | The smallest whole number that both divide. |
| `length x` | How many elements there are. |
| `list &rest l` | Make a list. |
| `list* first &rest others` | As list, but the last argument is the rest of the list, and not an element : (list\* 1 2 '(3 4)) is (1 2 3 4). **Returns** the list. |
| `list-all-packages` | Every package, in a new list. |
| `list-length l` | How long a list is. |
| `listp x` | Is it a list ? Only the first cons is looked at, so (1 . 2) is taken for one. **Returns** T if x is a cons or NIL. |
| `load name` | Read a file of Lisp, and run its forms. They are read one at a time, as in-package changes how the next is read. The package is put back afterwards. **Returns** T. |
| `logand &rest l` | The bits that are 1 in all of them. |
| `logbitp i n` | Is one bit of a number 1 ? |
| `logior &rest l` | The bits that are 1 in any of them. |
| `lognot n` | Every bit the other way. |
| `logtest a b` | Have two numbers any 1 bits in common ? |
| `logxor &rest l` | The bits that are 1 in an odd number of them. |
| `lower-case-p c` | Is it a small letter ? |
| `macro-function s` | The function that expands a macro, or NIL if the symbol isn't one. It takes the macro's arguments, not the whole form. |
| `macroexpand-1 x` | Expand a macro once. **Returns** the new form, and T if it was a macro. |
| `make-array n &key initial-element` | Make a vector. There are no arrays of more dimensions yet. |
| `make-bytes n` | Make an array of bytes. Ours, not Common Lisp's. |
| `make-hash-table &key test` | Make a table that finds things quickly. |
| `make-instance name &rest initargs` | Make an instance of a class. **Returns** the instance. |
| `make-list n &key initial-element` | Make a list of the same thing. |
| `make-package* name nicknames` | Make a package that uses nothing. Common Lisp's make-package is taken here by the structure's own function. |
| `make-string n` | Make a string of spaces. |
| `map type f s &rest more` | As mapcar, for any sequences. |
| `mapc f l` | Call a function with each element of a list, for what it does and not for its value. **Returns** the same list. |
| `mapcan f l` | Call a function that returns lists with each element of a list, and join the results. |
| `mapcar f l &rest more` | Call a function with each element of a list, or with the first of several lists, then their seconds, and so on, until one ends. **Returns** a list of what it returned. |
| `maphash f h` | Call a function with everything in a hash table, in no order. **Returns** NIL. |
| `maplist f l` | Call a function with a list, then with its rest, and so on until it is empty. **Returns** a list of what it returned. |
| `max a &rest more` | The largest of some numbers. |
| `member x l &key (test #'eql)` | Look for something in a list. **Returns** the rest of the list, starting with x, or NIL. |
| `member-if f l` | Look for the first element for which something is true. **Returns** the rest of the list, starting with it, or NIL. |
| `milliseconds` | Milliseconds since some time. They start again after six days. |
| `min a &rest more` | The smallest of some numbers. |
| `minusp n` | Is it less than 0 ? |
| `mod a b` | What is left over from floor, which has the sign of b. |
| `nconc &rest lists` | Join lists together by changing them, without copying. |
| `not x` | Is it false ? The same as null, but it reads better of an answer than of a list. **Returns** T if x is NIL, and NIL if it is anything else. |
| `notany f &rest s` | Is something true of no element ? |
| `notevery f &rest s` | Is there an element that something isn't true of ? |
| `nreverse l` | Turn a list round, using its own conses. The old list is spoiled, so use only what is returned. **Returns** the same conses, in the opposite order. |
| `nth n l` | One element of a list, or NIL if it isn't that long. |
| `nthcdr n l` | A list without its first n elements. |
| `null x` | Is it the empty list ? **Returns** T if x is NIL. |
| `numberp x` | Is it a number ? |
| `oddp n` | Is a whole number odd ? |
| `pairlis ks vs &optional l` | Make a list of pairs, for assoc, from a list of keys and one of values. |
| `parse-integer s &key (radix 10)` | Read a whole number from a string. It is an error if there is anything else there but spaces round it. |
| `plusp n` | Is it more than 0 ? |
| `position item s &key (test #'eql) (key #'identity) (start 0)` | Look for something in a sequence, and return its number, from 0, or NIL. position-if asks a function instead. |
| `prin1 x` | Print something as it would be typed, with quotes round strings. **Returns** x. |
| `prin1-to-string x` | What prin1 would print, as a string. |
| `princ x` | Print something for people to read, without quotes. **Returns** x. |
| `princ-to-string x` | What princ would print, as a string. |
| `print x` | Print something as it would be typed, and then start a new line. Common Lisp's starts the new line first. **Returns** x. |
| `print-object x stream` | Print something. A method for a class says how its instances are to look. The stream is where to, for format. |
| `random n` | A number that can't be guessed easily, though it is no good for secrets. **Returns** a whole number from 0 to one less than n. |
| `rassoc x l &key (test #'eql)` | Find a pair by its cdr. **Returns** the pair, or NIL. |
| `read-file name` | Read a whole file. Ours, not Common Lisp's. **Returns** its contents, as a string. |
| `read-from-string s` | Read the first form in a string. It isn't run. |
| `read-line` | Wait for a line to be typed. **Returns** the line, without its end. |
| `reduce f s &key (initial-value nil given) (key #'identity) from-end` | Combine all the elements into one, two at a time : (reduce #'+ '(1 2 3)) is (+ (+ 1 2) 3). |
| `release-lock x` | Give a lock up. |
| `rem a b` | What is left over from truncate, which has the sign of a. |
| `remhash k h` | Take something out of a hash table. **Returns** T if it was there. |
| `remove item s &key (test #'eql) (key #'identity)` | A sequence without one thing, however often it is there. |
| `remove-duplicates s &key (test #'eql)` | A sequence with each thing in it only once, where it was last. |
| `remove-if f s &key (key #'identity)` | A sequence without the elements that something is true of. |
| `remove-if-not f s &key (key #'identity)` | Only the elements that something is true of. |
| `report c` | What a condition says. Ours, not Common Lisp's, where printing the condition does it. **Returns** a string. |
| `rest x` | The list without its first element. The same as cdr. |
| `reverse s` | A sequence in the opposite order. |
| `rplaca c v` | Change the car of a cons. **Returns** the cons. |
| `rplacd c v` | Change the cdr of a cons. **Returns** the cons. |
| `save-world &optional (name *world-file*)` | Save everything. The machine starts with it from then on. Ours, not Common Lisp's. **Returns** the name. |
| `search what in &key (start 0)` | Look for a string in another. **Returns** where it starts, or NIL. |
| `second x` | The second element of a list, or NIL if there isn't one. |
| `set s v` | Change a special variable, by its symbol. **Returns** v. |
| `set-difference a b &key (test #'eql)` | What is in the first list, and not in the second. |
| `shadow names &optional (package *package*)` | Give a package symbols of its own, in place of those of the same name in the packages that it uses. **Returns** T. |
| `signal c` | Offer a condition to the handlers, the newest first. One from handler-case doesn't come back. While a function runs, only the handlers older than it are there. **Returns** NIL, if nothing took it. |
| `signum n` | Its sign : 1, 0 or -1. |
| `sleep seconds` | Wait. |
| `slot-boundp x name` | Has a slot got a value ? |
| `slot-makunbound x name` | Take a slot's value away. **Returns** the instance. |
| `slot-value x name` | Read a slot of an instance. setf can change it. |
| `some f s &rest more` | Is something true of any element ? It stops at the first. **Returns** what the function returned, or NIL. |
| `sort s before &key (key #'identity)` | Put a sequence in order, by merging, so equal things stay in the order that they were in. **Returns** the sequence in order. |
| `special-variable-p s` | Has defvar or something like it made this a special variable ? |
| `stable-sort s before &key (key #'identity)` | The same as sort, which is stable here. |
| `start-thread f &key (name "Thread")` | Start a function in a thread of its own. An error in it is reported, and ends only that thread. **Returns** the thread. |
| `string x` | Make something a string. |
| `string-downcase s` | A copy of a string in small letters. |
| `string-equal a b` | Are two strings the same but for capitals ? |
| `string-trim what s` | Take characters off both ends of a string. |
| `string-upcase s` | A copy of a string in capitals. |
| `string< a b` | Does one string come before another, in the order of the characters' codes ? **Returns** the place where they differ, or NIL. |
| `string= a b` | Are two strings the same, capitals and all ? |
| `string> a b` | Does one string come after another ? **Returns** the place where they differ, or NIL. |
| `stringp x` | Is it a string ? |
| `subseq s from &optional to` | Copy part of a sequence. |
| `subst new old x` | Change something for another, everywhere in a list and the lists in it. |
| `substitute new old s` | Change something for another, everywhere in a sequence. |
| `svref a i` | One element of a vector. Here it is the same as aref. |
| `symbol-function s` | A symbol's function. setf can change it. |
| `symbol-name s` | A symbol's name. **Returns** a string, without the : of a keyword. |
| `symbol-package s` | The package that a symbol belongs to. |
| `symbol-plist s` | All of a symbol's properties, as (key value key value ...). |
| `symbol-value s` | The value of a special variable, by its symbol. There are no checks : see boundp. |
| `symbolp x` | Is it a symbol ? NIL is one. |
| `terpri` | Start a new line. **Returns** NIL. |
| `third x` | The third element of a list, or NIL if there isn't one. |
| `thread-alive-p x` | Has a thread not ended ? |
| `thread-yield` | Let the other threads have a turn. |
| `throw tag value` | Leave everything up to the catch with the same tag. |
| `truncate a &optional (b 1)` | Divide whole numbers, and drop the fraction, so that it rounds towards 0. **Returns** how many times it goes, and what is left over. |
| `type-of x` | What type something is. **Returns** a symbol, which is its name for a structure. |
| `typep x type` | Is something of a type ? |
| `union a b &key (test #'eql)` | What is in either list. |
| `upper-case-p c` | Is it a capital letter ? |
| `use-package packages &optional (package *package*)` | See all that other packages export. It is an error if there would then be two symbols of one name. **Returns** T. |
| `values &rest l` | Return several values, up to four, or none. |
| `values-list l` | Return the elements of a list as several values, up to four. |
| `vector &rest l` | Make a vector from its elements. |
| `vectorp x` | Is it a vector ? Here a string isn't, as it is in Common Lisp. |
| `wait-until f` | Wait until something is true. |
| `write-file name text` | Write a whole file, in place of any that was there. Ours, not Common Lisp's. **Returns** the name. |
| `write-line s` | Print a string, and then start a new line. **Returns** the string. |
| `write-string s` | Print a string as it is. **Returns** the string. |
| `zerop n` | Is it 0 ? |

## Macros

| | |
| --- | --- |
| `and &rest forms` | Are they all true ? It stops at the first that isn't. **Returns** the value of the last, or NIL if one of them is. |
| `assert test &rest ignored` | Give an error if something isn't true. |
| `case key &rest clauses` | Choose by what something is, compared with eql. The keys are not evaluated. **Returns** the value of the clause's last form, or NIL if none matches. |
| `cond &rest clauses` | Do the first clause whose test is true. A clause that is only a test has the test's own value. **Returns** the value of that clause's last form, or NIL if no test is true. |
| `decf place &optional (by 1)` | Subtract from a place. **Returns** the new value. |
| `declaim &rest what` | Common Lisp's advice to its compiler. It is ignored. |
| `defclass name supers slots &rest options` | Define a class. It can be done again at any time : instances get the new slots, and keep the values of those that stay. **Returns** the name. |
| `defconstant name value` | Define something that shouldn't change. Here nothing stops it. **Returns** the name. |
| `defgeneric name parameters &rest options` | Say that a function is generic. defmethod does it too, so this is only needed to describe one. **Returns** the name. |
| `define-condition name parents slots &rest options` | Define a type of condition, as a structure. |
| `defmacro name parameters &rest body` | Define a macro : a function that is given what was typed, and returns what to compile instead. **Returns** the name. |
| `defmethod name &rest rest` | Define a method : what a generic function does for arguments of some classes. In it, (call-next-method) does what the next most particular one would have done, and (next-method-p) says whether there is one. **Returns** the name. |
| `defpackage name &rest options` | Define a package. **Returns** the package. |
| `defparameter name value` | Define a special variable, and give it this value even if it has one. **Returns** the name. |
| `defsetf name setter` | Say how setf changes a place. |
| `defstruct what &rest slots` | Define a type of structure. **Returns** the name. |
| `defun name parameters &rest body` | Define a function. **Returns** the name. |
| `defvar name &optional (value nil given)` | Define a special variable. If it has a value already it keeps it. **Returns** the name. |
| `destructuring-bind pattern form &rest body` | Take a list apart by a pattern that is like a function's parameters, with &optional, &key and lists inside it. |
| `do variables (test &rest results) &rest body` | A loop with variables that change together each time. |
| `do-symbols what &rest body` | Do the body for each of a package's own symbols. Common Lisp's does those that it uses, too. |
| `dolist (variable list &optional result) &rest body` | Do the body for each element of a list. return leaves it early. |
| `dotimes (variable count &optional result) &rest body` | Do the body a number of times, counting from 0. return leaves it early. |
| `ecase key &rest clauses` | As case, but it is an error if nothing matches. |
| `handler-bind bindings &rest body` | Call a function if there is a condition, while everything is still as it was. |
| `handler-case form &rest clauses` | Do something, and if there is an error, leave it and do something else. **Returns** the form's values, or those of the clause that was used. |
| `ignore-errors &rest body` | Do something, and carry on if there is an error. **Returns** its values, or NIL and the condition. |
| `in-package name` | Change to another package. What is read from then on is in it. **Returns** the package. |
| `incf place &optional (by 1)` | Add to a place. **Returns** the new value. |
| `loop &rest l` | Repeat, in something like English : (loop for i from 1 to 10 when (oddp i) collect i). With only forms it repeats them until return. **Returns** what collect, sum and the others gathered, or NIL. |
| `maphash-entries h` | The entries of a hash table, for the system's own macros. |
| `multiple-value-bind variables form &rest body` | Give names to the several values that a form returns. Missing ones are NIL, and there may be more than are named. |
| `multiple-value-list form` | All the values of a form, in a list. |
| `multiple-value-setq names form` | Put a form's values in variables. **Returns** the first value. |
| `or &rest forms` | Is any of them true ? It stops at the first that is. **Returns** the value of the first that isn't NIL, or NIL. |
| `pop place` | Take the first element off the list that is in a place. **Returns** the element. |
| `prog1 first &rest body` | Do several things, but return the value of the first. |
| `prog2 a b &rest body` | Do several things, but return the value of the second. |
| `psetq &rest pairs` | Change several variables at once : every value is worked out before any is changed. **Returns** NIL. |
| `push x place` | Put something on the front of the list that is in a place. **Returns** the new list. |
| `pushnew x place` | The same, if it isn't in the list already. **Returns** the list. |
| `return &optional value` | Leave the nearest block called NIL, which every loop has round it. |
| `setf &rest pairs` | Change places : (setf (car x) 5). A place is a variable, or something that defsetf or defstruct has said how to change, or a macro that becomes one. **Returns** the last value. |
| `time form` | Say how long something takes. **Returns** its value. |
| `typecase x &rest clauses` | Choose by what type something is. **Returns** the value of the clause's last form, or NIL if none matches. |
| `unless test &rest body` | Do the body if the test is false. **Returns** the value of the last form, or NIL if the test is true. |
| `when test &rest body` | Do the body if the test is true. **Returns** the value of the last form, or NIL if the test is false. |
| `while test &rest body` | Repeat while the test is true. Ours, not Common Lisp's. The compiler only knows %while, which has no block for return to leave. **Returns** NIL, unless return is used. |
| `with-accessors slots x &rest body` | Use accessors as if they were variables. |
| `with-lock lock &rest body` | Do something while no other thread has a lock. |
| `with-output-to-string ignored &rest body` | Collect what is printed. **Returns** a string. |
| `with-slots slots x &rest body` | Use slots as if they were variables. |
| `without-interrupts &rest body` | Keep other threads from running while the body does. It should be short. |

## Variables

| | |
| --- | --- |
| `*` | The last value that the listener printed. |
| `**` | The one before it. |
| `***` | The one before that. |
| `*at*` | How far reading has got in it. |
| `*change-system*` | T if the system's own functions can be defined again. |
| `*character-names*` | The characters that have names, as (code . name). |
| `*classes*` | The names of every class, so that those which inherit from one that changes can be found. |
| `*column-zero*` | Not used yet. It is for ~&, which needs to know if a line has been started. |
| `*debugger*` | The function to call with a condition that nothing has handled. |
| `*generics*` | The names of every generic function. |
| `*gensyms*` | How many gensym has made. |
| `*handlers*` | What handles conditions now, as (type . tag) from handler-case, or (type . function) from handler-bind, the newest first. |
| `*is-sealed*` | T when %seal has been done, as it only is once in a world's life. |
| `*lisp-package*` | COMMON-LISP, whose table is \*names\*. |
| `*names*` | Every symbol of COMMON-LISP and every keyword, by its name, with a : in front if it is a keyword. The first intern makes it. |
| `*nil-properties*` | NIL's property list. It is a cons, and so has no slot for one. |
| `*package*` | The package that names are looked for in. It is NIL until packages.lisp has started them. |
| `*packages*` | Every package. |
| `*print-to*` | Where printing goes : T for the screen, or a list that the characters' codes are put in, the last first. |
| `*report-with*` | How a message is filled in. The library sets it, as format is there. |
| `*seed*` | Where random has got to. Set it to have the same numbers again. |
| `*syntax*` | Names that have neither a function nor a value, but which macros and the compiler look for in what is typed. |
| `*text*` | What is being read. |
| `*threads*` | Every thread that hasn't ended, the newest first. The first is made when it is wanted. |
| `*world-file*` | Where the machine starts from, and save-world saves to. |
| `*write-structure*` | The function that prints a structure, which objects.lisp sets, or NIL. |

## Structures, and conditions

| | |
| --- | --- |
| `class` | A class. supers are names. direct is its own slots and slots includes those that it inherits, each as (name initargs initform-function). names is the slots' names in the order that instances have them. |
| `condition` | What every condition is. message is its text, and things are what it is about. |
| `end-of-text` | Reading stopped in the middle of something. The listener then waits for the rest. |
| `error` | Every error's type. |
| `generic` | A generic function. methods are lists of (qualifier specialisers function), and cache is what was worked out for each list of classes, or NIL if a method depends on a particular object. |
| `kernel-error` | An error that the kernel found, in C. |
| `lock` | Something that only one thread can have at a time. |
| `package` | A package. uses is a list of packages, exports the names that others can use, and table its own symbols by name, each in a list of one, as a symbol can be NIL. They are slots 1 to 5. setf doesn't know them while the first world is made. |
| `simple-error` | What error makes when it is given text. |
| `thread` | A thread. id is the kernel's number, or NIL when it has ended. result is what its function returned, and problem the condition that ended it, if one did. |
| `type-error` | Something was of the wrong type. datum is what it was, and expected-type what it should have been. |

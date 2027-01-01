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
| `acos x` | The angle that has this cosine. |
| `acquire-lock x` | Wait for a lock, and take it. |
| `add-to-menu text f` | Add something to the desktop's menu, in place of anything with the same text. |
| `adjoin x l &key (test #'eql)` | Put something on the front of a list if it isn't in it. |
| `all-threads` | Every thread that hasn't ended, in a new list. |
| `alpha-char-p c` | Is it a letter, from A to Z ? |
| `alphanumericp c` | Is it a letter or a decimal digit ? |
| `append &rest lists` | Join lists together. All but the last are copied. **Returns** one list with all their elements. |
| `apply f &rest arguments` | Call a function with its arguments in a list. **Returns** whatever it returns. |
| `apropos text` | Print every name with some text in it, and how each is called. |
| `apropos-list text` | Every name with some text in it. Those that start with % are the system's own, and aren't given. **Returns** a list, in order. |
| `aref a i` | One element of a vector, string or bytes. |
| `ash n by` | Shift a whole number. Nothing is lost to the left. |
| `asin x` | The angle that has this sine. |
| `ask text first done` | Ask for a line of text. |
| `assoc x l &key (test #'eql)` | Find a pair by its car, in a list of pairs. **Returns** the pair, or NIL. |
| `assoc-if f l` | Find the first pair whose car something is true of. **Returns** the pair, or NIL. |
| `atan y &optional (x 1)` | The angle that has this tangent, or the angle of the point (x,y). |
| `atom x` | Is it anything but a cons ? NIL is an atom, although it is a list too. **Returns** T if x isn't a cons. |
| `beep &optional (hertz 880) (seconds 0.1)` | Make a short sound, to be noticed. |
| `blend-rectangle w x y width height c amount` | Mix a colour with what is in a rectangle. |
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
| `ceiling a &optional (b 1)` | Divide, and round up. **Returns** how many times it goes, and what is left over, which isn't positive if b is. |
| `change-setting name value` | Change a setting, and keep it on the storage. A program can keep things of its own in the same way. |
| `char s i` | One character of a string. |
| `char-code c` | A character's number. **Returns** 0 to 255. |
| `char-downcase c` | A letter as a small one. Anything else is as it was. |
| `char-equal a b` | Are they the same but for capitals ? |
| `char-upcase c` | A letter as a capital. Anything else is as it was. |
| `char< a b` | Does one character come before another ? All the capitals come before the small letters. |
| `char= a &rest l` | Are characters all the same ? |
| `characterp x` | Is it a character ? |
| `class-of x` | The name of something's class. Common Lisp's returns the class itself. |
| `clear-input &optional s` | Forget what has been typed and not read. |
| `clear-window w` | Fill the inside of a window with its paper. |
| `close s &key abort` | Finish with a stream. A file that was being written goes to the storage. **Returns** T, or NIL if it was closed already. |
| `close-window w` | Close a window. **Returns** NIL. |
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
| `cos x` | The cosine of an angle. |
| `count item s &key (test #'eql) (key #'identity)` | How many times something is in a sequence. |
| `count-if f s &key (key #'identity)` | How many elements something is true of. |
| `current-thread` | The thread that is running. |
| `date-and-time` | The date and time here. Common Lisp's gives nine values, and there are only four here, so these are lists. **Returns** a list of the year, month and day, one of the hour, minute and second, and the day of the week, from 0 for Monday. |
| `delete item s &key (test #'eql) (key #'identity)` | The same as remove here. In Common Lisp it may spoil the sequence, so use only what it returns. |
| `delete-file name` | Delete a file, for good. |
| `describe x &optional to` | Print what is known about something : for a symbol, what it names, and for anything else, its type and what is in it. |
| `destroy-thread x` | End a thread. Its unwind-protects aren't run. |
| `digit-char-p c &optional (base 10)` | Is it a digit ? **Returns** what it is worth, or NIL. |
| `directory name` | What is in a folder, in order. Common Lisp's gives whole names, and has patterns. **Returns** a list of names, and those of folders end with /. |
| `do-package* f package` | Call a function with each of a package's own symbols. |
| `documentation x &optional kind` | What a function, macro or variable is for. **Returns** a string, or NIL if nobody wrote one. |
| `draw-circle w x y radius c &key filled` | Draw a circle. |
| `draw-line w x y x2 y2 c` | Draw a line, one pixel wide. |
| `draw-picture w x y width height pixels` | Draw a picture. |
| `draw-rectangle w x y width height c` | Draw the edges of a rectangle, one pixel wide. |
| `draw-text w x y text &key (font :mono) (colour :black) paper` | Write some text. **Returns** how far across the next would go. |
| `edit &optional (what nil given)` | Edit a file, or a function or anything else that has been defined. When a definition is run again, whatever uses it changes at once. **Returns** the window, or NIL if there is nothing to edit. |
| `editor-text w` | All of an editor's text. |
| `elt s i` | One element of any sequence. setf can change it. |
| `empty-window w` | Forget what a window has shown. |
| `eq a b` | Are they the very same object ? Use it for symbols, and eql for numbers. |
| `eql a b` | Are they the same object, or the same number of the same type ? 1 and 1.0 aren't. This is what most functions compare with. |
| `equal a b` | Do they look the same ? Lists are compared element by element, and strings by their characters. |
| `equalp a b` | Are they the same shape, and equal but for capitals ? 1 and 1.0 are, and it looks inside vectors. |
| `error what &rest things` | Report an error. If nothing handles it, it goes to \*debugger\*, and if there is none Lisp ends. |
| `eval x` | Compile and run a form. A progn's forms are done one at a time, as the first may define a macro that the next uses. **Returns** its values. |
| `evenp n` | Is a whole number even ? |
| `every f s &rest more` | Is something true of every element ? It stops at the first that it isn't true of. **Returns** T or NIL. Common Lisp's returns the last value. |
| `exp x` | e to a power. |
| `export symbols &optional (package *package*)` | Let other packages use some symbols. **Returns** T. |
| `expt base n` | A number to a power. |
| `fboundp s` | Has a symbol got a function ? |
| `fetch address` | Get a page, or any other file, from the internet. The certificates of https are checked. Ours, not Common Lisp's. **Returns** what is there, as a string. |
| `fetch-file address name` | Get a file from the internet, and keep it. **Returns** how many bytes there were. |
| `fifth l` | The fifth element of a list, or NIL if there isn't one. |
| `file-length s` | How many bytes there are in an open file. |
| `file-position s &optional position` | How far a file has got, in bytes. With a position, go there, which is only for reading. |
| `file-size name` | The size of a file that isn't open. Ours, not Common Lisp's. **Returns** how many bytes, or -1 for a folder, or NIL if there isn't one. |
| `fill v x` | Put the same thing in every element. **Returns** v. |
| `fill-rectangle w x y width height c` | Fill a rectangle. |
| `find item s &key (test #'eql) (key #'identity) (start 0)` | Look for something in a sequence, and return it, or NIL. find-if asks a function instead. |
| `find-class name &optional (errorp t)` | Find a class. **Returns** the class. |
| `find-package x` | Find a package. **Returns** the package, or NIL. |
| `find-symbol name &optional (package *package*)` | Look for a name without making it. **Returns** the symbol, and :internal, :external or :inherited, or NIL twice if there isn't one. |
| `finish-output &optional to` | Write what there is to the storage now, for a file. For anything else there is nothing to do. |
| `first x` | The first element of a list, or NIL if it is empty. The same as car. |
| `float x &optional like` | A number as a float. They have 24 bits, which is about 7 digits. |
| `floatp x` | Is it a number with a point ? |
| `floor a &optional (b 1)` | Divide, and round down. **Returns** how many times it goes, and what is left over. |
| `font-height font` | How high a font's lines are, in pixels. |
| `font-width font` | How wide a font's characters are, in pixels, or 0 if each has its own width. |
| `force-output &optional to` | The same as finish-output. |
| `format to text &rest arguments` | Print text, with things filled in : ~a for people, ~s as typed, ~d a number, ~x ~b ~o in other bases, ~5,2f with a point, ~c a character, ~% a new line, ~{ ~} for each of a list, ~[ ~; ~] to choose, and ~p for a plural s. **Returns** NIL, or the string. |
| `fourth x` | The fourth element of a list, or NIL if there isn't one. |
| `frequency x` | How fast a pitch is. **Returns** hertz. |
| `fresh-line &optional to` | Start a new line, unless this is the start of one. **Returns** T if it did. |
| `funcall f &rest arguments` | Call a function that is a value. **Returns** whatever it returns. |
| `functionp x` | Is it a function ? A symbol that has one isn't. |
| `gcd &optional (a 0) (b 0)` | The largest whole number that divides both. |
| `gensym &optional (prefix "G")` | Make a symbol that can't be the same as any other, for a macro's own variables. |
| `get s key &optional default` | A property of a symbol. setf can change it. |
| `get-output-stream-string s` | What has been printed to a string's stream, which is then empty again. **Returns** a string. |
| `get-universal-time` | The time, as a number of seconds since the start of 1900. The board gets the time from the internet. |
| `getf l key &optional default` | Find something in a list of the form (key value key value ...). |
| `gethash k h &optional default` | Look something up in a hash table. setf puts it there. **Returns** its value, and T if it was there. |
| `hash-table-count h` | How many things are in a hash table. |
| `hash-table-p x` | Is it a hash table ? |
| `i2c address bytes &optional (count 0)` | Write to something on the I2C bus, or read from it, or write and then read. Pin 5 is the clock and pin 6 the data. It runs at 100kHz. **Returns** a list of what was read, or T if nothing was to be. NIL if nothing answered. |
| `i2c-devices` | Look for what is on the I2C bus. **Returns** a list of the addresses that answer. |
| `identity x` | What it was given. |
| `import symbols &optional (package *package*)` | Make symbols of other packages a package's own. It is an error if it has another of the same name. **Returns** T. |
| `initialize-instance x &rest initargs` | Called by make-instance with a new instance, and the same arguments. An :after method is the usual way to add to it. |
| `input-stream-p s` | Can a stream be read ? |
| `inside-height w` | How high a window is inside its frame, in pixels. |
| `inside-width w` | How wide a window is inside its frame, in pixels. |
| `inspect x` | Look inside something, in a window. Click a part to look inside that. **Returns** x. |
| `integer-length n` | How many bits a whole number needs, without its sign. |
| `integerp x` | Is it a whole number, of any size ? |
| `intern name &optional (package *package*)` | Find the symbol with a name, or make it. |
| `intersection a b &key (test #'eql)` | What is in both lists. |
| `isqrt n` | The whole part of a square root, by Newton's method. |
| `join-thread x` | Wait for a thread to end. **Returns** what its function returned. |
| `key-typed (w editor) key` | What each key does. compatibility with other editors was chosen : Ctrl with C, X, V, Z, S, F and A. |
| `keywordp s` | Is it a keyword, such as :test ? |
| `last l` | The last cons of a list, not the last element. (car (last l)) is that. |
| `lcm a b` | The smallest whole number that both divide. |
| `length x` | How many elements there are. |
| `list &rest l` | Make a list. |
| `list* first &rest others` | As list, but the last argument is the rest of the list, and not an element : (list\* 1 2 '(3 4)) is (1 2 3 4). **Returns** the list. |
| `list-all-packages` | Every package, in a new list. |
| `list-length l` | How long a list is. |
| `listen &optional s` | Is there something to read already, without waiting ? |
| `listp x` | Is it a list ? Only the first cons is looked at, so (1 . 2) is taken for one. **Returns** T if x is a cons or NIL. |
| `load name` | Read a file of Lisp, and run its forms. They are read one at a time, as in-package changes how the next is read. The package is put back afterwards. **Returns** T. |
| `load-sound file &optional (name file)` | Read a recording : a WAV file, of 8 or 16 bits, in mono or stereo. **Returns** the sound, for play-sound. |
| `log x &optional base` | A logarithm. |
| `logand &rest l` | The bits that are 1 in all of them. |
| `logbitp i n` | Is one bit of a number 1 ? |
| `logior &rest l` | The bits that are 1 in any of them. |
| `lognot n` | Every bit the other way. |
| `logtest a b` | Have two numbers any 1 bits in common ? |
| `logxor &rest l` | The bits that are 1 in an odd number of them. |
| `lower-case-p c` | Is it a small letter ? |
| `lower-window w` | Put a window behind the others. |
| `macro-function s` | The function that expands a macro, or NIL if the symbol isn't one. It takes the macro's arguments, not the whole form. |
| `macroexpand-1 x` | Expand a macro once. **Returns** the new form, and T if it was a macro. |
| `make-array n &key initial-element` | Make a vector. There are no arrays of more dimensions yet. |
| `make-broadcast-stream &rest streams` | A stream that prints to several others. |
| `make-bytes n` | Make an array of bytes. Ours, not Common Lisp's. |
| `make-directory name` | Make a folder. Ours, not Common Lisp's. **Returns** its name. |
| `make-function-stream name &key writer reader` | A stream of your own. Ours, not Common Lisp's. **Returns** the stream. |
| `make-hash-table &key test` | Make a table that finds things quickly. |
| `make-instance name &rest initargs` | Make an instance of a class. **Returns** the instance. |
| `make-list n &key initial-element` | Make a list of the same thing. |
| `make-package* name nicknames` | Make a package that uses nothing. Common Lisp's make-package is taken here by the structure's own function. |
| `make-string n` | Make a string of spaces. |
| `make-string-input-stream text &optional (start 0) end` | A stream that reads a string. |
| `make-string-output-stream` | A stream that keeps what is printed to it, for get-output-stream-string. |
| `make-wave name f` | Make a wave, which goes round once for each turn of a note. **Returns** the sound, which play-note takes, as it does the name. |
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
| `mouse-dragged (w editor) x y` | Pull the mouse along to select. |
| `mouse-pressed (w text-view) x y button` | The left button on the scroll bar moves the text to there. Anywhere else, view-pressed is called. |
| `mouse-released (w notice-window) x y` | Any click closes a notice. |
| `name-window w title` | Change a window's title. |
| `nconc &rest lists` | Join lists together by changing them, without copying. |
| `network-state` | Is there a network ? **Returns** :ready, :off, :broken, :no-cable, or :no-address if it is still waiting for one. Then this machine's address. |
| `not x` | Is it false ? The same as null, but it reads better of an answer than of a list. **Returns** T if x is NIL, and NIL if it is anything else. |
| `notany f &rest s` | Is something true of no element ? |
| `notevery f &rest s` | Is there an element that something isn't true of ? |
| `notify text` | Tell the user something, in a window of its own. |
| `nreverse l` | Turn a list round, using its own conses. The old list is spoiled, so use only what is returned. **Returns** the same conses, in the opposite order. |
| `nth n l` | One element of a list, or NIL if it isn't that long. |
| `nthcdr n l` | A list without its first n elements. |
| `null x` | Is it the empty list ? **Returns** T if x is NIL. |
| `numberp x` | Is it a number ? |
| `oddp n` | Is a whole number odd ? |
| `open name &key (direction :input) (if-exists :supersede) (if-does-not-exist :usual) element-type external-format` | Open a file. with-open-file is easier, as that closes it too. **Returns** the stream. |
| `open-connection host port` | Connect to another computer. What is printed to the stream is sent at the end of each line, or by finish-output, and reading waits for a line. The return that many end their lines with is taken off. Ours, not Common Lisp's. **Returns** a stream, to close when it is finished with. |
| `open-listener` | Open another listener. **Returns** its window. |
| `open-output-window title &key (x 200) (y 120) (width 600) (height 360)` | Open a window to print to. **Returns** its stream. output-window-of gives the window. |
| `open-serial &optional (baud 115200) &key (bits 8) (parity :none)` | Use the serial port : pin 3 sends, and pin 4 receives. What is printed is sent at the end of each line, or by finish-output, and read-line waits for a line. On the PC it is TCP port 6511, if it was started with -uart. **Returns** a stream. |
| `open-stream-p s` | Is a stream still open ? |
| `open-window w` | Open a window, on top of the others. **Returns** the window. |
| `output-stream-p s` | Can a stream be printed to ? |
| `paint (w question-window)` | Draw a question. |
| `pairlis ks vs &optional l` | Make a list of pairs, for assoc, from a list of keys and one of values. |
| `parse-integer s &key (radix 10)` | Read a whole number from a string. It is an error if there is anything else there but spaces round it. |
| `peek-char &optional type s (eof-error t) eof-value recursive` | Look at the next character without taking it. |
| `pitch x` | The number of a pitch, which is how many half tones it is above the lowest C. 60 is the middle one. **Returns** the number. |
| `play-note pitch &optional (seconds 0.25) &key (sound :triangle) (volume 0.7) (pan 0) at (attack 0.005) (decay 0.1) (sustain 0.7) (release 0.1) cutoff slide hertz` | Play a note. It returns at once, and the note goes on. 16 can be heard together. |
| `play-sound sound &key (speed 1) (volume 1) (pan 0) at` | Play a recording. |
| `play-tune notes &rest options` | Play a tune. It returns once the last note has been given, which is usually at once, and the tune goes on. **Returns** when it ends, by sound-time, to start another part of it by. |
| `plusp n` | Is it more than 0 ? |
| `position item s &key (test #'eql) (key #'identity) (start 0)` | Look for something in a sequence, and return its number, from 0, or NIL. position-if asks a function instead. |
| `prin1 x &optional to` | Print something as it would be typed, with quotes round strings. **Returns** x. |
| `prin1-to-string x` | What prin1 would print, as a string. |
| `princ x &optional to` | Print something for people to read, without quotes. **Returns** x. |
| `princ-to-string x` | What princ would print, as a string. |
| `print x &optional to` | Print something as it would be typed, and then start a new line. Common Lisp's starts the new line first. **Returns** x. |
| `print-object (w window) to` | A window looks like #<LISTENER "Listener">. |
| `probe-file name` | Is there a file, or a folder, of this name ? **Returns** its name, or NIL. |
| `raise-window w` | Put a window on top of the others. What is typed goes to it. |
| `random n` | A number that can't be guessed easily, though it is no good for secrets. **Returns** a whole number from 0 to one less than n. |
| `rassoc x l &key (test #'eql)` | Find a pair by its cdr. **Returns** the pair, or NIL. |
| `read &optional s (eof-error t) eof-value recursive` | Read a form, which isn't run. From the keyboard, it waits until there is a whole one. |
| `read-byte s &optional (eof-error t) eof-value` | Read a byte. Every stream can be read by bytes or by characters. |
| `read-char &optional s (eof-error t) eof-value recursive` | Read a character. |
| `read-file name` | Read a whole file. Ours, not Common Lisp's. **Returns** its contents, as a string. |
| `read-from-string s &optional (eof-error t) eof-value` | Read the first form in a string. It isn't run. **Returns** the form, and how far it got. |
| `read-line &optional s (eof-error t) eof-value recursive` | Read a line. From the keyboard, it waits for one. **Returns** the line without its end, and T if the file stopped before the line did. |
| `read-pin pin &optional pull-up` | Read one of the connector's pins, that isn't being used for anything else. **Returns** 0 or 1. |
| `read-sequence to s &key (start 0) end` | Fill a string or a vector from a stream. A string gets characters, and anything else bytes. **Returns** the first that wasn't filled. |
| `reduce f s &key (initial-value nil given) (key #'identity) from-end` | Combine all the elements into one, two at a time : (reduce #'+ '(1 2 3)) is (+ (+ 1 2) 3). |
| `release-lock x` | Give a lock up. |
| `rem a b` | What is left over from truncate, which has the sign of a. |
| `remhash k h` | Take something out of a hash table. **Returns** T if it was there. |
| `remove item s &key (test #'eql) (key #'identity)` | A sequence without one thing, however often it is there. |
| `remove-duplicates s &key (test #'eql)` | A sequence with each thing in it only once, where it was last. |
| `remove-if f s &key (key #'identity)` | A sequence without the elements that something is true of. |
| `remove-if-not f s &key (key #'identity)` | Only the elements that something is true of. |
| `rename-file name new` | Give a file another name, which can be in another folder. There mustn't be one of that name. **Returns** the new name. |
| `repaint w` | Draw all of the inside of a window again. |
| `report c` | What a condition says. Ours, not Common Lisp's, where printing the condition does it. **Returns** a string. |
| `rest x` | The list without its first element. The same as cdr. |
| `reverse s` | A sequence in the opposite order. |
| `rgb red green blue` | Make a colour. |
| `round a &optional (b 1)` | The nearest whole number. Halves go to the even one. **Returns** the whole number, and what is left over. |
| `rplaca c v` | Change the car of a cons. **Returns** the cons. |
| `rplacd c v` | Change the cdr of a cons. **Returns** the cons. |
| `save-world &optional (name *world-file*)` | Save everything. The machine starts with it from then on. Ours, not Common Lisp's. **Returns** the name. |
| `scroll-to` | Moving to the end of an output window makes it follow what is printed. |
| `search what in &key (start 0)` | Look for a string in another. **Returns** where it starts, or NIL. |
| `second x` | The second element of a list, or NIL if there isn't one. |
| `serial-receive` | What has come from the serial port. It doesn't wait. **Returns** a string, which is empty if nothing has. |
| `serial-send s` | Send bytes on the serial port, exactly as they are. open-serial has to have been used first. |
| `set s v` | Change a special variable, by its symbol. **Returns** v. |
| `set-difference a b &key (test #'eql)` | What is in the first list, and not in the second. |
| `set-volume n` | How loud everything is. |
| `setting name` | One of the settings. **Returns** its value. |
| `shadow names &optional (package *package*)` | Give a package symbols of its own, in place of those of the same name in the packages that it uses. **Returns** T. |
| `shape-window w x y &optional (width (window-width w)) (height (window-height w))` | Move a window, or change its size. It is kept where its title can be reached. |
| `show-error` | Show the last error, and what was running. Click a function to edit it, or a value to look inside it. **Returns** NIL. |
| `show-files &optional (name "/software/lisp-machine/")` | Show the files on the storage. **Returns** the window. |
| `show-menu items &optional (x *mouse-x*) (y *mouse-y*)` | Show a menu where the mouse is. What it does is done after the menu has gone. |
| `show-settings` | Show the settings, to be changed. |
| `signal c` | Offer a condition to the handlers, the newest first. One from handler-case doesn't come back. While a function runs, only the handlers older than it are there. **Returns** NIL, if nothing took it. |
| `signum n` | Its sign : 1, 0 or -1. |
| `silence` | Stop everything that is playing, and what is still to come. |
| `sin x` | The sine of an angle. |
| `sleep seconds` | Wait. |
| `slot-boundp x name` | Has a slot got a value ? |
| `slot-makunbound x name` | Take a slot's value away. **Returns** the instance. |
| `slot-value x name` | Read a slot of an instance. setf can change it. |
| `some f s &rest more` | Is something true of any element ? It stops at the first. **Returns** what the function returned, or NIL. |
| `sort s before &key (key #'identity)` | Put a sequence in order, by merging, so equal things stay in the order that they were in. **Returns** the sequence in order. |
| `sound-time` | Seconds since the sound was started. It is what notes start by. |
| `special-variable-p s` | Has defvar or something like it made this a special variable ? |
| `spi bytes &key (hertz 1000000) (mode 0)` | Send bytes by SPI, and get as many back. Pin 7 is in, 8 out, 9 the clock and 10 the select, which is low while it happens. **Returns** a list of what came back. |
| `sqrt x` | A square root, as a float. |
| `stable-sort s before &key (key #'identity)` | The same as sort, which is stable here. |
| `start-thread f &key (name "Thread")` | Start a function in a thread of its own. An error in it is reported, and ends only that thread. **Returns** the thread. |
| `stop-thread x` | Stop what a thread is doing. A listener's goes back to its prompt, and any other ends. Its unwind-protects are run. |
| `streamp x` | Is it a stream ? |
| `string x` | Make something a string. |
| `string-downcase s` | A copy of a string in small letters. |
| `string-equal a b` | Are two strings the same but for capitals ? |
| `string-left-trim what s` | A string without some characters at its start. |
| `string-right-trim what s` | A string without some characters at its end. |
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
| `tan x` | The tangent of an angle. |
| `terpri &optional to` | Start a new line. **Returns** NIL. |
| `text-width text &optional (font :sans)` | How wide some text would be, in pixels. |
| `third x` | The third element of a list, or NIL if there isn't one. |
| `thread-alive-p x` | Has a thread not ended ? |
| `thread-yield` | Let the other threads have a turn. |
| `throw tag value` | Leave everything up to the catch with the same tag. |
| `truncate a &optional (b 1)` | Divide, and drop the fraction, so that it rounds towards 0. **Returns** how many times it goes, and what is left over. |
| `type-of x` | What type something is. **Returns** a symbol, which is its name for a structure. |
| `type-text w text` | Put text where the caret is, as if it had been typed. Each line that ends is sent. |
| `typep x type` | Is something of a type ? |
| `union a b &key (test #'eql)` | What is in either list. |
| `unread-char c &optional s` | Put back the character that was just read. |
| `upper-case-p c` | Is it a capital letter ? |
| `use-package packages &optional (package *package*)` | See all that other packages export. It is an error if there would then be two symbols of one name. **Returns** T. |
| `values &rest l` | Return several values, up to four, or none. |
| `values-list l` | Return the elements of a list as several values, up to four. |
| `vector &rest l` | Make a vector from its elements. |
| `vectorp x` | Is it a vector ? Here a string isn't, as it is in Common Lisp. |
| `view-columns w` | How many characters fit across a view. |
| `view-height w` | How many rows fit down a view. |
| `view-pressed (w editor) row column button` | A click puts the caret there. With Shift, or if the mouse is pulled along, it selects. |
| `view-rows (w editor) rows columns` | What an editor shows : its lines, and one at the bottom about them. |
| `view-typed (w listener)` | What is being typed goes after the prompt. |
| `wait-until f` | Wait until something is true. |
| `wheel-turned (w text-view) clicks` | The wheel moves a view's text. |
| `window-at x y` | The window that is at a place. **Returns** the window, or the desktop. |
| `window-closed (w listener)` | A listener that is closed ends its thread. |
| `window-menu (w editor)` | What an editor's menu has. |
| `window-resized (w window)` | A window has a new size. It will be painted after this. |
| `window-restarted (w listener)` | A listener that was in a saved world has a new thread. |
| `window-update (w text-view)` | Show what has changed in a view. The system calls it many times a second. |
| `write-byte n to` | Write a byte. **Returns** the byte. |
| `write-char c &optional to` | Print a character as it is. **Returns** the character. |
| `write-file name text` | Write a whole file, in place of any that was there. Ours, not Common Lisp's. **Returns** the name. |
| `write-line s &optional to` | Print a string, and then start a new line. **Returns** the string. |
| `write-pin pin level` | Set one of the connector's pins, which is at 3.3V for 1, and must never have more than that put on it. |
| `write-sequence x to &key (start 0) end` | Write a string, or a vector of bytes or characters. **Returns** x. |
| `write-string s &optional to &key (start 0) end` | Print a string as it is. **Returns** the string. |
| `y-or-n-p &optional (text "") &rest arguments` | Ask a question, until the answer is y or n. **Returns** T for yes. |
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
| `defconstant name value &optional text` | Define something that shouldn't change. Here nothing stops it. **Returns** the name. |
| `defgeneric name parameters &rest options` | Say that a function is generic. defmethod does it too, so this is only needed to describe one. **Returns** the name. |
| `define-condition name parents slots &rest options` | Define a type of condition, as a structure. |
| `defmacro name parameters &rest body` | Define a macro : a function that is given what was typed, and returns what to compile instead. **Returns** the name. |
| `defmethod name &rest rest` | Define a method : what a generic function does for arguments of some classes. In it, (call-next-method) does what the next most particular one would have done, and (next-method-p) says whether there is one. **Returns** the name. |
| `defpackage name &rest options` | Define a package. **Returns** the package. |
| `defparameter name value &optional text` | Define a special variable, and give it this value even if it has one. **Returns** the name. |
| `defsetf name setter` | Say how setf changes a place. |
| `defstruct what &rest slots` | Define a type of structure. **Returns** the name. |
| `defun name parameters &rest body` | Define a function. A string at the start of the body is its documentation. **Returns** the name. |
| `defvar name &optional (value nil given) text` | Define a special variable. If it has a value already it keeps it. **Returns** the name. |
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
| `with-input-from-string binding &rest body` | Read from a string. **Returns** what the body does. |
| `with-lock lock &rest body` | Do something while no other thread has a lock. |
| `with-open-file binding &rest body` | Open a file, use it, and close it. **Returns** what the body does. |
| `with-open-stream binding &rest body` | Use a stream, and close it however that ends. If it isn't by getting to the end of the body, a file that was being written is left as it was before. **Returns** what the body does. |
| `with-output-to-string binding &rest body` | Collect what is printed to a stream. If the name is \*standard-output\*, that is all printing. **Returns** a string. |
| `with-slots slots x &rest body` | Use slots as if they were variables. |
| `without-interrupts &rest body` | Keep other threads from running while the body does. It should be short. |

## Variables

| | |
| --- | --- |
| `*` | The last value that the listener printed. |
| `**` | The one before it. |
| `***` | The one before that. |
| `*alt*` | T while an Alt key is down. |
| `*at*` | How far reading has got in it. |
| `*bar-width*` | How wide a scroll bar is, in pixels. |
| `*body-forms*` | Things whose bodies go two spaces in from their bracket. |
| `*built-in-sounds*` | The sounds that C has already, in the order of their numbers. |
| `*caps-lock*` | T if Caps Lock is on. |
| `*change-system*` | T if the system's own functions can be defined again. |
| `*character-names*` | The characters that have names, as (code . name). |
| `*classes*` | The names of every class, so that those which inherit from one that changes can be found. |
| `*clipboard*` | What was cut or copied last. |
| `*clipped*` | What is drawn last is cut to the clip, which is a region as a vector. This is the one that the device has. |
| `*colour-schemes*` | The colours that can be chosen : the desktop, titles, and the titles of the windows that aren't in front. |
| `*colours*` | The colours that have names. |
| `*control*` | T while a Control key is down, for key-typed and the mouse's methods. |
| `*debugger*` | The function to call with a condition that nothing has handled. |
| `*desktop*` | What is behind all of the windows. |
| `*display-height*` | How high the display is, in pixels. |
| `*display-width*` | How wide the display is, in pixels. It is set when the machine starts. |
| `*error-output*` | Where a program should print what has gone wrong. |
| `*first-settings*` | What each setting is, until it is changed. |
| `*first-theme*` | The colours that the system started with. The rest of them stay as they are. |
| `*fonts*` | The fonts, in the order of their numbers in C. |
| `*generics*` | The names of every generic function. |
| `*gensyms*` | How many gensym has made. |
| `*grab*` | What has hold of the mouse : a function of what happened (:moved, :released or :pressed) and where, or NIL. |
| `*handlers*` | What handles conditions now, as (type . tag) from handler-case, or (type . function) from handler-bind, the newest first. |
| `*is-sealed*` | T when %seal has been done, as it only is once in a world's life. |
| `*item-height*` | How high each of a menu's items is, in pixels. |
| `*key-names*` | The names of the other keys, by their USB codes. |
| `*keyboard*` | What each key gives, from USB code 4 : without Shift, and with it. |
| `*keyboards*` | The keyboards, as \*keyboard\* has them, but for the pound sign. |
| `*last-error*` | The last error : the condition, and then the functions that were running, the last to be called first. Each is (name value ...), where the values are what it was working with. |
| `*letters*` | How many half tones above C each letter is, from A. |
| `*link-colour*` | The colour of what can be clicked. |
| `*lisp-package*` | COMMON-LISP, whose table is \*names\*. |
| `*listeners*` | How many listeners there have been. |
| `*main-menu*` | What the desktop's menu has, as (text . function). Programs can add to it with add-to-menu. |
| `*most-lines*` | The most lines that a window keeps. |
| `*mouse-x*` | Where the mouse is on the display. |
| `*mouse-y*` | And how far down. |
| `*names*` | Every symbol of COMMON-LISP and every keyword, by its name, with a : in front if it is a keyword. The first intern makes it. |
| `*next-sound*` | The next number for a sound. C has 8 to 127 for them. |
| `*nil-properties*` | NIL's property list. It is a cons, and so has no slot for one. |
| `*note-error*` | A function of a condition that is called when an error reaches a listener, or ends a thread, before anything is undone. Or NIL. |
| `*package*` | The package that names are looked for in. It is NIL until packages.lisp has started them. |
| `*packages*` | Every package. |
| `*painting*` | While paint is called, the region that has to be drawn, as a vector. Otherwise NIL. |
| `*query-io*` | What to ask a person questions on. |
| `*report-with*` | How a message is filled in. The library sets it, as format is there. |
| `*seed*` | Where random has got to. Set it to have the same numbers again. |
| `*settings*` | The settings : names and values. |
| `*shift*` | T while a Shift key is down. |
| `*sounds*` | Every sound that somebody made, the newest first. |
| `*standard-input*` | Where reading is from, if nothing else is said. |
| `*standard-output*` | Where printing goes : a stream (streams.lisp). Inside this file it can also be a list, which the characters' codes are put in, the last first, and until there are streams it is T, for the screen. |
| `*stream-put*` | The function that gives a stream one character, as (function stream code), which streams.lisp sets. |
| `*syntax*` | Names that have neither a function nor a value, but which macros and the compiler look for in what is typed. |
| `*terminal-io*` | The screen and the keyboard, as a stream. |
| `*text*` | What is being read. |
| `*theme*` | The colours that the system draws with, by name. |
| `*threads*` | Every thread that hasn't ended, the newest first. The first is made when it is wanted. |
| `*title-height*` | How high a title is, in pixels. |
| `*trace-output*` | Where a program should print what is for finding faults. |
| `*windows*` | Every open window, the top one first. The desktop isn't one. |
| `*world-file*` | Where the machine starts from, and save-world saves to. |
| `*write-structure*` | The function that prints a structure, which objects.lisp sets, or NIL. |
| `*zones*` | The time zones, in the order that C has them (network/src/clock.c). |
| `pi` | The ratio of a circle's circumference to its diameter. |

## Structures, and conditions

| | |
| --- | --- |
| `class` | A class. supers are names. direct is its own slots and slots includes those that it inherits, each as (name initargs initform-function). names is the slots' names in the order that instances have them. |
| `condition` | What every condition is. message is its text, and things are what it is about. |
| `desktop-window` | What is behind the windows. |
| `editor` | An editor. The caret is at row and column, and wanted is the column that it goes back to on longer lines. mark is where a selection started, as (row . column), or NIL. left is how many columns the text has been moved. file is a file's name, or NIL for a definition. saved is the vector as it was when it was last saved, undo and redo have earlier and later ones, and typing is T while characters are being typed one after another, which are undone together. message is shown at the bottom. |
| `end-of-file` | There is nothing more to read. |
| `end-of-text` | Reading stopped in the middle of something. The listener then waits for the rest. |
| `error` | Every error's type. |
| `file-error` | Something is wrong with a file. |
| `generic` | A generic function. methods are lists of (qualifier specialisers function), and cache is what was worked out for each list of classes, or NIL if a method depends on a particular object. |
| `kernel-error` | An error that the kernel found, in C. |
| `list-window` | A window with a list in it. rows are (row . function), where the row is as for any text view, and the function, which has no arguments, is called when it is clicked. It can be NIL. maker, if there is one, makes them again. |
| `listener` | A window to talk to Lisp in. typed is what is on its line and hasn't been sent, and at where the caret is. ready has the lines that have been, the first first. history has them all, the last first, and back is how far up it the arrow keys have gone. |
| `lock` | Something that only one thread can have at a time. |
| `network-error` | Something went wrong with the network. |
| `notice-window` | Something to be read, with a button to close it. |
| `output-window` | A window with a stream. lines has what has been printed, the last line first, and line is the one that isn't finished, of which length characters are used. count is how many lines there are. follow is T to keep the end in view. |
| `package` | A package. uses is a list of packages, exports the names that others can use, and table its own symbols by name, each in a list of one, as a symbol can be NIL. They are slots 1 to 5. setf doesn't know them while the first world is made. |
| `popup-menu` | A menu. items is a list of (text . function), and NIL for a line. chosen is the number of the one that is under the mouse. moved is T once the mouse has been to an item, so that letting go of the button chooses. pulled is T once the mouse has been moved from where it was when the menu was shown. |
| `question-window` | A question with a line to answer in. done is a function of the answer. |
| `simple-error` | What error makes when it is given text. |
| `sound` | A wave or a recording. number is C's for it, and data a string that C makes it from, with bits, channels, rate, start and size as C wants them. |
| `stream` | Something to read from, or print to. direction is :input, :output, :io or :closed. text is what there is to read, and at how far that has got, or what has been written, and at how much of it there is. file is the name, if it is one. writer, if there is one, is given each character's code instead. reader gives another line when text runs out, or NIL if there will never be one. fresh is T at the start of a line. manager, if there is one, is a function that is given :finish when all that has been printed should go where it is going, and :close when it is closed. |
| `text-view` | A window of rows of text. shown has the rows that are on the display, and shown-caret where the caret was. top is how far down the text has been moved, in rows. bar is where the scroll bar's thumb was, as (top . height). |
| `thread` | A thread. id is the kernel's number, or NIL when it has ended. result is what its function returned, and problem the condition that ended it, if one did. |
| `type-error` | Something was of the wrong type. datum is what it was, and expected-type what it should have been. |
| `window` | A window. x, y, width and height are all of it, with its frame. visible is the region of it that can be seen, and clip is the part of that inside the frame, as a vector. fresh is T if it has moved, so that all of it is drawn again. paper is the colour that it is cleared to, or NIL if paint draws every pixel. framed is NIL for a menu, and the desktop. |

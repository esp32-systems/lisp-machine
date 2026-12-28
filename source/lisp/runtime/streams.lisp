;;; *******************************************************************************************
;;;
;;;     Name :      streams.lisp
;;;     Purpose :   Streams : the screen and keyboard, files, and strings, all read and written the same way.
;;;     Date :      27th December 2026
;;;     Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
;;;
;;; *******************************************************************************************
;;;
;;;     A file is held whole while it is open. One that is being written goes to the storage when it is closed, or by finish-output.
;;;     So nothing is half written, but it has to fit in the memory.

;;; Something to read from, or print to. direction is :input, :output, :io or :closed. text is what there is to read, and at how far
;;; that has got, or what has been written, and at how much of it there is. file is the name, if it is one. writer, if there is one, is
;;; given each character's code instead. reader gives another line when text runs out, or NIL if there will never be one. fresh is T at
;;; the start of a line. manager, if there is one, is a function that is given :finish when all that has been printed should go where it
;;; is going, and :close when it is closed.
(defstruct stream name direction (text "") (at 0) file writer reader (fresh t) manager)

;;; Is it a stream ?
;;;
;;;     x  anything
(defun streamp (x) (stream-p x))

;;; There is nothing more to read.
(defstruct (end-of-file (:include error)) stream)

;;; Something is wrong with a file.
(defstruct (file-error (:include error)) pathname)

;;; Report that something is wrong with a file.
;;;
;;;     text  what
;;;     name  the file
(defun %file-error (text name) (error (make-file-error :message text :things (list name) :pathname name)))

;;; Give a stream one character. All printing comes here.
;;;
;;;     s  the stream
;;;     n  the character's code
(defun %stream-put (s n)
  (unless (streamp s) (%wrong-type s 'stream))
  (cond ((stream-writer s) (funcall (stream-writer s) n))
        ((not (eq (stream-direction s) :output)) (error "that stream can't be written to :" s))
        (t (let ((text (stream-text s)) (at (stream-at s)))
             (when (>= at (%size text))
               (let ((new (make-string (max 64 (* 2 at)))))
                 (dotimes (i at) (%set-byte new i (%byte text i)))
                 (%set-slot s 3 new) (setq text new)))
             (%set-byte text at n)
             (%set-slot s 4 (+ at 1)))))
  (%set-slot s 8 (eq n 10)))
(setq *stream-put* #'%stream-put)

;;; The next line that is typed, for the keyboard's stream.
;;;
;;;     Returns  it, or NIL if there will never be another
(defun %keyboard-line () (let ((l (%read-line))) (%set-slot *terminal-io* 8 t) l))

(setq *terminal-io* (make-stream :name "Terminal" :direction :io :writer (lambda (n) (%service 1 n nil nil)) :reader #'%keyboard-line))
(setq *standard-output* *terminal-io*)

;;; Where reading is from, if nothing else is said.
(defvar *standard-input* *terminal-io*)

;;; Where a program should print what has gone wrong.
(defvar *error-output* *terminal-io*)

;;; Where a program should print what is for finding faults.
(defvar *trace-output* *terminal-io*)

;;; What to ask a person questions on.
(defvar *query-io* *terminal-io*)

;;; The stream to read from.
;;;
;;;     s        a stream, or NIL for *standard-input*, or T for the keyboard
;;;     Returns  the stream
(defun %in (s)
  (let ((s (cond ((null s) *standard-input*) ((eq s t) *terminal-io*) (t s))))
    (unless (streamp s) (%wrong-type s 'stream))
    (unless (member (stream-direction s) '(:input :io)) (error "that stream can't be read :" s))
    s))

;;; What reading does at the end.
;;;
;;;     s        the stream
;;;     wanted   T if it is an error
;;;     value    what to return if it isn't
(defun %at-end (s wanted value) (if wanted (error (make-end-of-file :message "that is the end of" :things (list s) :stream s)) value))

;;; The next character of a stream, which isn't taken. The keyboard waits for a line.
;;;
;;;     s        the stream
;;;     Returns  its code, or NIL at the end
(defun %stream-peek (s)
  (cond ((< (stream-at s) (%size (stream-text s))) (%byte (stream-text s) (stream-at s)))
        ((null (stream-reader s)) nil)
        (t (let ((line (funcall (stream-reader s))))
             (if (null line) nil
                 (progn (%set-slot s 3 (%concatenate line (code-char 10))) (%set-slot s 4 0) (%stream-peek s)))))))

;;; Reading

;;; Read a character.
;;;
;;;     s              the stream, if it isn't *standard-input*
;;;     eof-error      T for an error at the end, which is usual
;;;     eof-value      what to return there if not
;;;     recursive      is ignored
(defun read-char (&optional s (eof-error t) eof-value recursive)
  (let* ((s (%in s)) (c (%stream-peek s)))
    (if (null c) (%at-end s eof-error eof-value) (progn (%set-slot s 4 (+ (stream-at s) 1)) (code-char c)))))

;;; Look at the next character without taking it.
;;;
;;;     type           NIL for the very next, or T to go past any spaces first, or a character to go on to
;;;     s              the stream, if it isn't *standard-input*
;;;     eof-error      T for an error at the end, which is usual
;;;     eof-value      what to return there if not
;;;     recursive      is ignored
(defun peek-char (&optional type s (eof-error t) eof-value recursive)
  (let* ((s (%in s)) (c (%stream-peek s)))
    (%while (and c type (if (eq type t) (%blank c) (not (eq c (char-code type)))))
      (%set-slot s 4 (+ (stream-at s) 1)) (setq c (%stream-peek s)))
    (if (null c) (%at-end s eof-error eof-value) (code-char c))))

;;; Put back the character that was just read.
;;;
;;;     c  the character
;;;     s  the stream, if it isn't *standard-input*
(defun unread-char (c &optional s)
  (let ((s (%in s))) (when (= (stream-at s) 0) (error "nothing has been read from" s)) (%set-slot s 4 (- (stream-at s) 1)) nil))

;;; Read a line. From the keyboard, it waits for one.
;;;
;;;     s              the stream, if it isn't *standard-input*
;;;     eof-error      T for an error at the end, which is usual
;;;     eof-value      what to return there if not
;;;     recursive      is ignored
;;;     Returns        the line without its end, and T if the file stopped before the line did
(defun read-line (&optional s (eof-error t) eof-value recursive)
  (let ((s (%in s)))
    (if (null (%stream-peek s)) (values (%at-end s eof-error eof-value) t)
        (let* ((text (stream-text s)) (from (stream-at s)) (to from) (size (%size text)))
          (%while (and (< to size) (not (eq (%byte text to) 10))) (setq to (+ to 1)))
          (%set-slot s 4 (min size (+ to 1)))
          (values (%part text from to) (= to size))))))

;;; Read a form, which isn't run. From the keyboard, it waits until there is a whole one.
;;;
;;;     s              the stream, if it isn't *standard-input*
;;;     eof-error      T for an error at the end, which is usual
;;;     eof-value      what to return there if not
;;;     recursive      is ignored
(defun read (&optional s (eof-error t) eof-value recursive)
  (let* ((s (%in s)) (nothing (list nil)) (more (list nil)) (x more))
    (%stream-peek s)
    (%while (eq x more)
      (let ((*text* (stream-text s)) (*at* (stream-at s)))
        (setq x (handler-case (if (%skip) (%read) nothing) (end-of-text () more)))
        (unless (eq x more)
          (when (and (%blank (%peek)) (not (eq x nothing))) (%next)) ; the space or new line that ended it
          (%set-slot s 4 *at*)))
      (when (or (eq x more) (and (eq x nothing) (stream-reader s)))
        (let ((line (if (stream-reader s) (funcall (stream-reader s)) nil)))
          (cond (line (%set-slot s 3 (%concatenate (%part (stream-text s) (stream-at s) (%size (stream-text s))) line (code-char 10)))
                      (%set-slot s 4 0) (setq x more))
                ((eq x more) (error (make-end-of-file :message "that stops in the middle of something :" :things (list s) :stream s)))))))
    (if (eq x nothing) (%at-end s eof-error eof-value) x)))

;;; Read a byte. Every stream can be read by bytes or by characters.
;;;
;;;     s              the stream
;;;     eof-error      T for an error at the end, which is usual
;;;     eof-value      what to return there if not
(defun read-byte (s &optional (eof-error t) eof-value)
  (let ((c (read-char s eof-error nil))) (if c (char-code c) eof-value)))

;;; Fill a string or a vector from a stream. A string gets characters, and anything else bytes.
;;;
;;;     to             what to fill
;;;     s              the stream
;;;     start          the first to fill
;;;     end            the first not to, if that isn't its end
;;;     Returns        the first that wasn't filled
(defun read-sequence (to s &key (start 0) end)
  (let ((end (or end (length to))) (c t))
    (%while (and c (< start end))
      (setq c (read-char s nil))
      (when c (setf (aref to start) (if (stringp to) c (char-code c))) (setq start (+ start 1))))
    start))

;;; Is there something to read already, without waiting ?
;;;
;;;     s  the stream, if it isn't *standard-input*
(defun listen (&optional s) (let ((s (%in s))) (< (stream-at s) (%size (stream-text s)))))

;;; Forget what has been typed and not read.
;;;
;;;     s  the stream, if it isn't *standard-input*
(defun clear-input (&optional s) (let ((s (%in s))) (when (stream-reader s) (%set-slot s 3 "") (%set-slot s 4 0)) nil))

;;; Writing. print, princ, prin1, write-string, write-line, terpri, fresh-line and format are in text.lisp and library.lisp

;;; Print a character as it is.
;;;
;;;     c        the character
;;;     to       a stream, if it isn't to go to *standard-output*
;;;     Returns  the character
(defun write-char (c &optional to) (%printing to (%write-code (char-code c))) c)

;;; Write a byte.
;;;
;;;     n        0 to 255
;;;     to       the stream
;;;     Returns  the byte
(defun write-byte (n to) (%stream-put (%out to) (logand n 255)) n)

;;; Write a string, or a vector of bytes or characters.
;;;
;;;     x        the string or vector
;;;     to       the stream
;;;     start    the first to write
;;;     end      the first not to, if that isn't its end
;;;     Returns  x
(defun write-sequence (x to &key (start 0) end)
  (let ((end (or end (length x))) (to (%out to)))
    (%while (< start end)
      (let ((c (elt x start))) (%stream-put to (if (characterp c) (char-code c) (logand c 255))))
      (setq start (+ start 1)))
    x))

;;; Write what there is to the storage now, for a file. For anything else there is nothing to do.
;;;
;;;     to  a stream, if it isn't *standard-output*
(defun finish-output (&optional to)
  (let ((s (%out to)))
    (when (stream-manager s) (funcall (stream-manager s) :finish))
    (when (and (stream-file s) (eq (stream-direction s) :output))
      (unless (%service 6 (stream-file s) (%part (stream-text s) 0 (stream-at s)) nil) (%file-error "it can't be written" (stream-file s))))
    nil))

;;; The same as finish-output.
;;;
;;;     to  a stream, if it isn't *standard-output*
(defun force-output (&optional to) (finish-output to))

;;; Files

;;; Open a file. with-open-file is easier, as that closes it too.
;;;
;;;     name               the file. If it starts with / it is on the storage
;;;     direction          :input or :output
;;;     if-exists          for output : :supersede to write a new one, :append to add to it, :error, or NIL to return NIL
;;;     if-does-not-exist  :error, :create, or NIL to return NIL. It is usually :error for input, and :create for output
;;;     element-type       is ignored, as any stream can do bytes and characters
;;;     external-format    is ignored. A character is a byte
;;;     Returns            the stream
(defun open (name &key (direction :input) (if-exists :supersede) (if-does-not-exist :usual) element-type external-format)
  (let* ((there (probe-file name)) (missing (if (eq if-does-not-exist :usual) (if (eq direction :input) :error :create) if-does-not-exist)))
    (unless (member direction '(:input :output)) (error "a file can be opened for :input or :output, and not" direction))
    (cond ((and (not there) (eq missing :error)) (%file-error "there is no such file" name))
          ((and (not there) (null missing)) nil)
          ((eq direction :input) (make-stream :name name :file name :direction :input :text (if there (read-file name) "")))
          ((and there (null if-exists)) nil)
          ((and there (eq if-exists :error)) (%file-error "there is a file already" name))
          (t (let* ((text (if (and there (eq if-exists :append)) (read-file name) "")) (n (%size text)))
               (make-stream :name name :file name :direction :output :text text :at n :fresh (or (= n 0) (eq (%byte text (- n 1)) 10))))))))

;;; Finish with a stream. A file that was being written goes to the storage.
;;;
;;;     s        the stream
;;;     abort    T to leave the file as it was before
;;;     Returns  T, or NIL if it was closed already
(defun close (s &key abort)
  (cond ((eq (stream-direction s) :closed) nil)
        ((eq s *terminal-io*) (error "the terminal can't be closed"))
        (t (unless abort (finish-output s))
           (when (stream-manager s) (funcall (stream-manager s) :close))
           (%set-slot s 2 :closed) (%set-slot s 3 "") (%set-slot s 4 0) (%set-slot s 6 nil)
           t)))

;;; Use a stream, and close it however that ends. If it isn't by getting to the end of the body, a file that was being written is left
;;; as it was before.
;;;
;;;     binding  (variable stream)
;;;     body     what to do
;;;     Returns  what the body does
(defmacro with-open-stream (binding &rest body)
  (let ((done (gensym)) (s (car binding)))
    `(let ((,s ,(cadr binding)) (,done nil))
       (unwind-protect (multiple-value-prog1 (progn ,@body) (setq ,done t))
         (when ,s (close ,s :abort (not ,done)))))))

;;; Open a file, use it, and close it.
;;;
;;;     binding  (variable name option ...), and the options are open's
;;;     body     what to do
;;;     Returns  what the body does
(defmacro with-open-file (binding &rest body)
  `(with-open-stream (,(car binding) (open ,@(cdr binding))) ,@body))

;;; How far a file has got, in bytes. With a position, go there, which is only for reading.
;;;
;;;     s         the stream
;;;     position  where to go to
(defun file-position (s &optional position)
  (cond ((null position) (stream-at s))
        ((not (eq (stream-direction s) :input)) (error "only a file that is being read can go to another place"))
        (t (%set-slot s 4 (cond ((eq position :start) 0) ((eq position :end) (%size (stream-text s))) (t (max 0 (min position (%size (stream-text s))))))) t)))

;;; How many bytes there are in an open file.
;;;
;;;     s  the stream
(defun file-length (s) (if (eq (stream-direction s) :output) (stream-at s) (%size (stream-text s))))

;;; Is there a file, or a folder, of this name ?
;;;
;;;     name     the file
;;;     Returns  its name, or NIL
(defun probe-file (name) (if (%service 18 name nil nil) name nil))

;;; The size of a file that isn't open. Ours, not Common Lisp's.
;;;
;;;     name     the file
;;;     Returns  how many bytes, or -1 for a folder, or NIL if there isn't one
(defun file-size (name) (%service 18 name nil nil))

;;; Delete a file, for good.
;;;
;;;     name  the file
(defun delete-file (name)
  (unless (probe-file name) (%file-error "there is no such file" name))
  (or (%service 19 name nil nil) (%file-error "it can't be deleted" name))
  t)

;;; Give a file another name, which can be in another folder. There mustn't be one of that name.
;;;
;;;     name     the file
;;;     new      its new name, in full
;;;     Returns  the new name
(defun rename-file (name new)
  (unless (probe-file name) (%file-error "there is no such file" name))
  (when (probe-file new) (%file-error "there is a file already" new))
  (or (%service 20 name new nil) (%file-error "it can't be renamed" name))
  new)

;;; Make a folder. Ours, not Common Lisp's.
;;;
;;;     name     the folder
;;;     Returns  its name
(defun make-directory (name) (if (or (probe-file name) (%service 21 name nil nil)) name (%file-error "the folder can't be made" name)))

;;; What is in a folder, in order. Common Lisp's gives whole names, and has patterns.
;;;
;;;     name     the folder
;;;     Returns  a list of names, and those of folders end with /
(defun directory (name)
  (let ((s (make-string-input-stream (or (%service 22 name nil nil) (%file-error "there is no such folder" name)))) (l nil) (x nil))
    (%while (setq x (read-line s nil)) (push x l))
    (sort l #'string<)))

;;; Strings

;;; A stream that reads a string.
;;;
;;;     text   the string
;;;     start  the first character to read
;;;     end    the first not to, if that isn't its end
(defun make-string-input-stream (text &optional (start 0) end)
  (make-stream :name "String" :direction :input :text (if (or end (/= start 0)) (subseq text start end) text)))

;;; A stream that keeps what is printed to it, for get-output-stream-string.
(defun make-string-output-stream () (make-stream :name "String" :direction :output))

;;; What has been printed to a string's stream, which is then empty again.
;;;
;;;     s        the stream
;;;     Returns  a string
(defun get-output-stream-string (s)
  (let ((text (%part (stream-text s) 0 (stream-at s)))) (%set-slot s 3 "") (%set-slot s 4 0) (%set-slot s 8 t) text))

;;; Collect what is printed to a stream. If the name is *standard-output*, that is all printing.
;;;
;;;     binding  (name)
;;;     body     what prints to it
;;;     Returns  a string
(defmacro with-output-to-string (binding &rest body)
  `(let ((,(car binding) (make-string-output-stream))) ,@body (get-output-stream-string ,(car binding))))

;;; Read from a string.
;;;
;;;     binding  (name string), and it can have :start and :end
;;;     body     what reads from it
;;;     Returns  what the body does
(defmacro with-input-from-string (binding &rest body)
  (let ((start (cadr (member :start binding))) (end (cadr (member :end binding))))
    `(let ((,(car binding) (make-string-input-stream ,(cadr binding) ,(or start 0) ,end))) ,@body)))

;;; A stream that prints to several others.
;;;
;;;     streams  the others. If there are none, what is printed is lost
(defun make-broadcast-stream (&rest streams)
  (make-stream :name "Broadcast" :direction :output :writer (lambda (n) (dolist (s streams) (%stream-put s n)))))

;;; A stream of your own. Ours, not Common Lisp's.
;;;
;;;     name     for people to see
;;;     writer   a function that is given the code of each character that is printed, if it can be printed to
;;;     reader   a function that returns the next line, or NIL if there are no more, if it can be read
;;;     Returns  the stream
(defun make-function-stream (name &key writer reader)
  (make-stream :name name :writer writer :reader reader :direction (if reader (if writer :io :input) :output)))

;;; Can a stream be read ?
;;;
;;;     s  the stream
(defun input-stream-p (s) (if (member (stream-direction s) '(:input :io)) t nil))

;;; Can a stream be printed to ?
;;;
;;;     s  the stream
(defun output-stream-p (s) (if (member (stream-direction s) '(:output :io)) t nil))

;;; Is a stream still open ?
;;;
;;;     s  the stream
(defun open-stream-p (s) (not (eq (stream-direction s) :closed)))

;;; A stream looks like #<STREAM name>.
(defmethod print-object ((s stream) to) (format to "#<STREAM ~a>" (stream-name s)) s)

;;; Ask a question, until the answer is y or n.
;;;
;;;     text       as for format
;;;     arguments  what to fill in
;;;     Returns    T for yes
(defun y-or-n-p (&optional (text "") &rest arguments)
  (let ((answer nil))
    (%while (not (member answer '("Y" "N") :test #'equal))
      (fresh-line *query-io*) (apply #'format *query-io* text arguments) (princ " (y or n) " *query-io*)
      (setq answer (string-upcase (string-trim " " (read-line *query-io*)))))
    (equal answer "Y")))

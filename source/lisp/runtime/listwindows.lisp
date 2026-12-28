;;; *******************************************************************************************
;;;
;;;     Name :      listwindows.lisp
;;;     Purpose :   Windows of things to choose : the inspector, what went wrong, and the files. And asking for a line of text.
;;;     Date :      27th December 2026
;;;     Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
;;;
;;; *******************************************************************************************

;;; A window with a list in it. rows are (row . function), where the row is as for any text view, and the function, which has no
;;; arguments, is called when it is clicked. It can be NIL. maker, if there is one, makes them again.
(defstruct (list-window (:include text-view)) rows maker)

;;; The rows of a list.
;;;
;;;     w        the window
;;;     rows     how many can be seen
;;;     columns  how many characters across
(defmethod view-rows ((w list-window) rows columns)
  (let* ((all (list-window-rows w)) (l nil))
    (dolist (x (nthcdr (text-view-top w) all)) (when (= rows 0) (return nil)) (push (%cut-row (car x) columns) l) (setq rows (- rows 1)))
    (values (nreverse l) nil (length all))))

;;; Cut a row to what fits.
;;;
;;;     row      a string, or a list of parts
;;;     columns  how many characters fit across
(defun %cut-row (row columns)
  (if (stringp row) (if (> (length row) columns) (subseq row 0 columns) row)
      (let ((l nil))
        (dolist (part row (nreverse l))
          (let ((n (length (car part))))
            (cond ((<= n columns) (push part l) (setq columns (- columns n)))
                  (t (push (cons (subseq (car part) 0 columns) (cdr part)) l) (return (nreverse l)))))))))

;;; Clicking a row does what it is for.
;;;
;;;     w       the window
;;;     row     which one that can be seen
;;;     column  how many characters across
;;;     button  :left or :right
(defmethod view-pressed ((w list-window) row column button)
  (let ((x (nth (+ row (text-view-top w)) (list-window-rows w))))
    (cond ((eq button :right) (let ((items (window-menu w))) (when items (show-menu items))))
          ((cdr x) (funcall (cdr x))))))

;;; The keys that move a list.
;;;
;;;     w    the window
;;;     key  the key
(defmethod key-typed ((w list-window) key)
  (let ((page (- (view-height w) 2)) (top (text-view-top w)))
    (case key
      (:up (scroll-to w (- top 1))) (:down (scroll-to w (+ top 1))) (:page-up (scroll-to w (- top page))) (:page-down (scroll-to w (+ top page)))
      (:home (scroll-to w 0)) (:end (scroll-to w 1000000)) (#\Escape (close-window w)))))

;;; Make a list's rows again.
;;;
;;;     w  the window
(defun %remake-rows (w) (when (list-window-maker w) (setf (list-window-rows w) (funcall (list-window-maker w)))) w)

;;; The colour of what can be clicked.
(defvar *link-colour* #x2050A0)

;;; Something as text on one line, that isn't too long.
;;;
;;;     x      anything
;;;     width  the most characters
(defun %short (x &optional (width 200))
  (let ((s (handler-case (%shown x t) (error () "(it can't be printed)"))))
    (when (> (length s) width) (setq s (%concatenate (subseq s 0 width) (code-char 8))))
    (substitute #\Space #\Newline s)))

;;; The inspector

;;; What an object is made of.
;;;
;;;     x        anything
;;;     Returns  a list of (name . value)
(defun %parts-of (x)
  (cond ((null x) nil)
        ((symbolp x)
         (append (if (boundp x) (list (cons "Value" (symbol-value x))) nil)
                 (cond ((macro-function x) (list (cons "Macro" (macro-function x)))) ((fboundp x) (list (cons "Function" (symbol-function x)))) (t nil))
                 (list (cons "Name" (symbol-name x)) (cons "Package" (symbol-package x)) (cons "Properties" (symbol-plist x)))))
        ((consp x) (let ((l nil) (i 0)) (%while (and (consp x) (< i 1000)) (push (cons i (car x)) l) (setq x (cdr x)) (setq i (+ i 1)))
                     (when x (push (cons (if (consp x) "The rest" "After the .") x) l)) (nreverse l)))
        ((stringp x) nil)
        ((hash-table-p x) (let ((l nil)) (maphash (lambda (k v) (push (cons k v) l)) x) (nreverse l)))
        ((vectorp x) (let ((l nil)) (dotimes (i (min 1000 (length x)) (nreverse l)) (push (cons i (aref x i)) l))))
        ((functionp x) (let ((l nil)) (dotimes (i (- (%size x) 2)) (push (cons (format nil "Constant ~d" i) (%slot x (+ i 2))) l))
                         (cons (cons "Name" (%function-name x)) (nreverse l))))
        ((%instancep x) (mapcar (lambda (s) (cons s (if (slot-boundp x s) (slot-value x s) "(it has no value)"))) (class-names (get (type-of x) '%class))))
        ((%structurep x) (let ((i 0)) (mapcar (lambda (s) (setq i (+ i 1)) (cons (car s) (%slot x i))) (get (%slot x 0) '%slots))))
        (t nil)))

;;; Show something in an inspector's window.
;;;
;;;     w  the window
;;;     x  what to show
;;;     l  what was shown before it, the last first
(defun %inspect-in (w x l)
  (setf (text-view-top w) 0)
  (name-window w (%concatenate "Inspector : " (%short x 60)))
  (setf (list-window-maker w)
        (lambda ()
          (append (list (cons (list (list (%short x) nil nil :bold)) nil) (cons (format nil "It is of the type ~a." (string-downcase (%short (type-of x)))) nil))
                  (if l (list (cons (list (list (%concatenate (code-char 14) " Back") *link-colour*)) (lambda () (%inspect-in w (car l) (cdr l))))) nil)
                  (list (cons "" nil))
                  (mapcar (lambda (p) (cons (list (list (%pad-to (if (stringp (car p)) (car p) (%short (car p) 30)) 20) #x606870) (list (%short (cdr p)) *link-colour*))
                                            (lambda () (%inspect-in w (cdr p) (cons x l)))))
                          (%parts-of x)))))
  (%remake-rows w))

;;; Text made longer, with spaces.
;;;
;;;     s  the text
;;;     n  how long it should be
(defun %pad-to (s n) (if (< (length s) n) (%concatenate s (make-string (- n (length s)))) (%concatenate s " ")))

;;; Look inside something, in a window. Click a part to look inside that.
;;;
;;;     x        anything
;;;     Returns  x
(defun inspect (x)
  (let ((w (make-list-window :x 330 :y 130 :width 700 :height 420)))
    (%inspect-in w x nil) (open-window w)
    x))

;;; What a list's menu has.
;;;
;;;     w  the window
(defmethod window-menu ((w list-window)) (if (list-window-maker w) (list (cons "Look again" (lambda () (%remake-rows w))) (cons "Close" (lambda () (close-window w)))) nil))

;;; What went wrong

;;; The last error : the condition, and then the functions that were running, the last to be called first. Each is (name value ...),
;;; where the values are what it was working with.
(defvar *last-error* nil)

;;; The functions that are running in this thread, from what is on its stack. A function's frame has its values, then the function that
;;; called it, and then where to go back to. apply puts what it needs there too, the other way round, and with an address after it.
;;;
;;;     most     the most functions to give
;;;     Returns  a list of (name value ...), the last to be called first
(defun %running (most)
  (let ((i 0) (frames nil) (values nil) (kind 1) (name '%running))
    (%while (and (/= kind 0) (< (length frames) most))
      (setq kind (%service 29 i nil nil))
      (let ((f (car values)))
        (case kind
          (1 (push (%service 28 i nil nil) values))
          (2 (when (functionp f) (push (cons name (reverse (cdr values))) frames) (setq name (%function-name f))) (setq values nil))
          (3 (when (functionp f) (setq name (%function-name f))) (setq values nil))
          (4 (push (cons name (reverse (cdr values))) frames) (setq name nil) (setq values nil))))
      (setq i (+ i 1)))
    (nreverse frames)))

;;; Remember where an error happened. It is called before anything has been undone. The listener's own functions are left out.
;;;
;;;     c  the condition
(defun %note-error (c)
  (let ((l (%running 60)) (hidden '(%running %note-error signal error %wrong-type %kernel-error)))
    (%while (and l (or (member (caar l) hidden) (consp (caar l)))) (setq l (cdr l)))
    (let ((wanted nil)) (%while (and l (not (eq (caar l) 'listen-to-user))) (push (car l) wanted) (setq l (cdr l))) (setq l (nreverse wanted)))
    (setq *last-error* (cons c l))))
(setq *note-error* #'%note-error)

;;; Show the last error, and what was running. Click a function to edit it, or a value to look inside it.
;;;
;;;     Returns  NIL
(defun show-error ()
  (if (null *last-error*) (notify "Nothing has gone wrong yet.")
      (let ((c (car *last-error*)) (rows nil))
        (push (cons (list (list (report c) #xA02020 nil :bold)) (lambda () (inspect c))) rows)
        (push (cons "What was running, the last to be called first." nil) rows)
        (push (cons "Click a name to edit it, or a value to look inside it." nil) rows)
        (dolist (f (cdr *last-error*))
          (let ((name (car f)))
            (push (cons "" nil) rows)
            (push (cons (list (list (%short name) *link-colour* nil :bold)) (lambda () (when (symbolp name) (edit name)))) rows)
            (dolist (v (cdr f)) (let ((v v)) (push (cons (list (list "    ") (list (%short v) *link-colour*)) (lambda () (inspect v))) rows)))))
        (open-window (make-list-window :title "What went wrong" :x 260 :y 90 :width 800 :height 480 :rows (nreverse rows)))
        nil)))

;;; Files

;;; Show a folder in a window.
;;;
;;;     w     the window
;;;     name  the folder, ending with /
(defun %show-folder (w name)
  (setf (text-view-top w) 0)
  (name-window w (%concatenate "Files : " name))
  (setf (list-window-maker w)
        (lambda ()
          (append
            (if (equal name "/") nil
                (list (cons (list (list (%concatenate (code-char 14) " Back") *link-colour*))
                            (lambda () (let ((i (- (length name) 1))) (%while (not (eq (char name (- i 1)) #\/)) (setq i (- i 1))) (%show-folder w (subseq name 0 i)))))))
            (mapcar (lambda (x)
                      (let* ((whole (%concatenate name x)) (folder (eq (char x (- (length x) 1)) #\/)))
                        (cons (if folder (list (list x *link-colour* nil :bold)) (list (list (%pad-to x 40) *link-colour*) (list (format nil "~10d" (file-size whole)) #x606870)))
                              (if folder (lambda () (%show-folder w whole)) (lambda () (%file-menu w whole))))))
                    (directory name)))))
  (%remake-rows w))

;;; What can be done with a file.
;;;
;;;     w     the folder's window
;;;     name  the file
(defun %file-menu (w name)
  (show-menu (list (cons "Edit" (lambda () (edit name)))
                   (cons "Load" (lambda () (%run-for-window (lambda () (load name)) name)))
                   nil
                   (cons "Rename" (lambda () (ask "Its new name" name (lambda (new) (rename-file name new) (%remake-rows w)))))
                   (cons "Delete" (lambda () (ask "To delete it, type yes" "" (lambda (a) (when (equal (string-downcase a) "yes") (delete-file name) (%remake-rows w)))))))))

;;; Show the files on the storage.
;;;
;;;     name     the folder to start with, ending with /
;;;     Returns  the window
(defun show-files (&optional (name "/lisp-machine/"))
  (let ((w (make-list-window :x 380 :y 80 :width 560 :height 440))) (%show-folder w name) (open-window w)))

;;; Do something in a thread of its own, that prints to a listener, so that the windows carry on.
;;;
;;;     f     what to do, with no arguments
;;;     name  what to call it
(defun %run-for-window (f name)
  (let* ((l (or (find-if #'listener-p *windows*) (open-listener))) (s (output-window-stream l)))
    (start-thread (lambda ()
                    (let ((*standard-output* s) (*terminal-io* s) (*package* (find-package "CL-USER")))
                      (let ((x (funcall f))) (format t "~&; ~a : ~a~%" name (%short x)))))
                  :name name)))

;;; Asking for a line

;;; A question with a line to answer in. done is a function of the answer.
(defstruct (question-window (:include window)) text (answer "") done)

;;; Ask for a line of text.
;;;
;;;     text   the question
;;;     first  what the answer is to start with
;;;     done   a function that is called with the answer, unless it is cancelled with Escape
(defun ask (text first done)
  (open-window (make-question-window :title text :answer first :done done :paper (%theme :menu) :x (truncate (- *display-width* 520) 2)
                                     :y (truncate *display-height* 3) :width 520 :height (+ *title-height* 48))))

;;; Draw a question.
;;;
;;;     w  the window
(defmethod paint ((w question-window))
  (let* ((s (question-window-answer w)) (s (if (> (length s) 52) (subseq s (- (length s) 52)) s)))
    (fill-rectangle w 11 9 (- (inside-width w) 22) 26 #xFFFFFF)
    (draw-rectangle w 10 8 (- (inside-width w) 20) 28 (%theme :frame))
    (fill-rectangle w (draw-text w 16 13 s :paper :white) 12 2 20 #xD04010)))

;;; What each key does in a question.
;;;
;;;     w    the window
;;;     key  the key
(defmethod key-typed ((w question-window) key)
  (let* ((s (question-window-answer w)) (n (length s)))
    (cond ((eq key #\Newline) (close-window w) (funcall (question-window-done w) s))
          ((eq key #\Escape) (close-window w))
          ((eq key #\Backspace) (when (> n 0) (setf (question-window-answer w) (subseq s 0 (- n 1)))))
          ((and *control* (eql key #\v)) (setf (question-window-answer w) (%concatenate s (substitute #\Space #\Newline *clipboard*))))
          ((and (characterp key) (not *control*) (>= (char-code key) 32)) (setf (question-window-answer w) (%concatenate s key))))
    (repaint w)))

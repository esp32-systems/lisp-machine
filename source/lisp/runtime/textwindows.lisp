;;; *******************************************************************************************
;;;
;;;     Name :      textwindows.lisp
;;;     Purpose :   Windows of text, windows to print to, and the listener's.
;;;     Date :      27th December 2026
;;;     Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
;;;
;;; *******************************************************************************************
;;;
;;;     A text view shows rows of characters that are all the same width. It asks for all of them many times a second, with view-rows,
;;;     and draws those that are different from what is on the display. So nothing has to say what it has changed, and printing a lot is
;;;     as quick as printing a little. A row is a string, or a list of parts, each (text ink paper).

;;; A window of rows of text. shown has the rows that are on the display, and shown-caret where the caret was. top is how far down the
;;; text has been moved, in rows. bar is where the scroll bar's thumb was, as (top . height).
(defstruct (text-view (:include window)) (shown nil) shown-caret (font :mono) (cell-width 9) (cell-height 18) (top 0) bar)

;;; How wide a scroll bar is, in pixels.
(defvar *bar-width* 14)

;;; How many characters fit across a view.
;;;
;;;     w  the view
(defun view-columns (w) (max 1 (truncate (- (inside-width w) *bar-width* 6) (text-view-cell-width w))))

;;; How many rows fit down a view.
;;;
;;;     w  the view
(defun view-height (w) (max 1 (truncate (- (inside-height w) 4) (text-view-cell-height w))))

;;; What a view should be showing.
;;;
;;;     w        the view
;;;     rows     how many rows it has
;;;     columns  how many characters across
;;;     Returns  three values : a list of rows, the caret as (row . column) or NIL, and how many rows there are in all
(defmethod view-rows ((w text-view) rows columns) (values nil nil 0))

;;; Move a view's text.
;;;
;;;     w    the view
;;;     top  the number of the row that should be at the top. It is kept inside the text
(defmethod scroll-to ((w text-view) top)
  (multiple-value-bind (rows caret total) (view-rows w (view-height w) (view-columns w))
    (setf (text-view-top w) (max 0 (min top (- total (view-height w)))))))

;;; Draw a row, and clear the rest of its line.
;;;
;;;     w      the view
;;;     i      which row it is, from the top
;;;     row    a string, or a list of parts
;;;     caret  where the caret is in it, or NIL
(defun %draw-row (w i row caret)
  (let* ((cell (text-view-cell-width w)) (height (text-view-cell-height w)) (x 4) (y (+ 2 (* i height))) (paper (or (window-paper w) #xFFFFF8))
         (font (text-view-font w)) (end (- (inside-width w) *bar-width*)))
    (fill-rectangle w 0 y 4 height paper)
    (dolist (part (if (stringp row) (list (list row)) row))
      (when (> (length (car part)) 0)
        (setq x (draw-text w x y (car part) :font (or (cadddr part) font) :colour (or (cadr part) #x202428) :paper (or (caddr part) paper)))))
    (when (< x end) (fill-rectangle w x y (- end x) height paper))
    (when caret (fill-rectangle w (+ 3 (* caret cell)) y 2 height (if (eq w (car *windows*)) #xD04010 #xB0B0B0)))))

;;; Draw a view's scroll bar, if it has changed.
;;;
;;;     w      the view
;;;     total  how many rows there are in all
;;;     again  T to draw it even if it hasn't
(defun %draw-bar (w total again)
  (let* ((rows (view-height w)) (space (- (inside-height w) 16)) (height (if (<= total rows) space (max 16 (truncate (* space rows) total))))
         (top (if (<= total rows) 0 (truncate (* (- space height) (text-view-top w)) (- total rows)))) (x (- (inside-width w) *bar-width*)))
    (when (or again (not (equal (text-view-bar w) (cons top height))))
      (setf (text-view-bar w) (cons top height))
      (fill-rectangle w x 0 *bar-width* top (%theme :bar))
      (fill-rectangle w x (+ top height) *bar-width* (- (+ space 2) top height) (%theme :bar))
      (fill-rectangle w x top *bar-width* height (%theme (if (<= total rows) :bar :thumb)))
      (when (< top 1) (draw-line w x 0 (+ x *bar-width* -1) 0 (%theme :bar))))))

;;; How far some new rows are from the old ones, if they have only moved up.
;;;
;;;     new      a list of rows
;;;     old      the ones that are on the display
;;;     Returns  how many rows, or 0
(defun %moved-up (new old)
  (let ((n 1) (l (cdr old)))
    (%while (and l (< n 12))
      (when (and (equal (car l) (car new)) (or (null (cdr l)) (equal (cadr l) (cadr new))) (not (equal (car new) ""))
                 (let ((a l) (b new) (same t)) (%while (and same (cddr a)) (setq same (equal (car a) (car b))) (setq a (cdr a)) (setq b (cdr b))) same))
        (setq old nil) (setq l nil))
      (unless (null l) (setq l (cdr l)) (setq n (+ n 1))))
    (if (null old) n 0)))

;;; Make a view show what it should.
;;;
;;;     w      the view
;;;     again  T to draw every row, because they aren't on the display
(defun %show-view (w again)
  (let ((rows (view-height w)))
    (multiple-value-bind (new caret total) (view-rows w rows (view-columns w))
      (let* ((old (text-view-shown w)) (was (text-view-shown-caret w)) (i 0) (height (text-view-cell-height w)) (clip (window-clip w)))
        (setq new (append new (let ((l nil)) (dotimes (k (- rows (length new)) l) (push "" l)))))
        (unless (or again (null old) (equal (car old) (car new)))
          (let ((by (%moved-up new old)))                 ; copying it up is quicker than drawing it all, if nothing is on top of it
            (when (and (> by 0) (= (%size clip) 4) (= (%slot clip 3) (inside-height w)) (= (%slot clip 2) (inside-width w)))
              (when was (%draw-row w (car was) (nth (car was) old) nil) (setq was nil))
              (let* ((r (%inside w)) (y (+ (cadr r) 2)))
                (%draw clip 7 (vector (car r) (+ y (* by height)) (- (caddr r) *bar-width*) (* (- rows by) height) (car r) y) nil))
              (setq old (append (nthcdr by old) (let ((l nil)) (dotimes (k by l) (push 'none l))))))))
        (setf (text-view-shown w) new)
        (setf (text-view-shown-caret w) caret)
        (dolist (row new)
          (when (or again (not (equal row (car old))) (and (not (equal was caret)) (or (eql i (car was)) (eql i (car caret)))))
            (%draw-row w i row (if (eql i (car caret)) (cdr caret) nil)))
          (setq old (cdr old)) (setq i (+ i 1)))
        (%draw-bar w total again)))))

;;; Show what has changed in a view. The system calls it many times a second.
;;;
;;;     w  the view
(defmethod window-update ((w text-view)) (when (window-visible w) (%show-view w nil)))

;;; Draw all of a view.
;;;
;;;     w  the view
(defmethod paint ((w text-view)) (%show-view w t))

;;; The wheel moves a view's text.
;;;
;;;     w       the view
;;;     clicks  how far
(defmethod wheel-turned ((w text-view) clicks) (scroll-to w (- (text-view-top w) (* 3 clicks))))

;;; The left button on the scroll bar moves the text to there. Anywhere else, view-pressed is called.
;;;
;;;     w       the view
;;;     x       how far across
;;;     y       how far down
;;;     button  :left or :right
(defmethod mouse-pressed ((w text-view) x y button)
  (if (and (eq button :left) (> x (- (inside-width w) *bar-width*)))
      (progn (%scroll-with-mouse w y)
             (let ((top (cadr (%inside w))))
               (setq *grab* (lambda (what x y) (if (eq what :moved) (%scroll-with-mouse w (- y top)) (setq *grab* nil))))))
      (view-pressed w (max 0 (truncate (- y 2) (text-view-cell-height w))) (max 0 (round (- x 4) (text-view-cell-width w))) button)))

;;; Move a view's text to where the mouse is on its scroll bar.
;;;
;;;     w  the view
;;;     y  how far down that is
(defun %scroll-with-mouse (w y)
  (multiple-value-bind (rows caret total) (view-rows w (view-height w) (view-columns w))
    (scroll-to w (- (truncate (* total y) (max 1 (inside-height w))) (truncate (view-height w) 2)))))

;;; A button has gone down in a view, and not on its scroll bar.
;;;
;;;     w       the view
;;;     row     which of the rows that can be seen
;;;     column  how many characters across
;;;     button  :left or :right
(defmethod view-pressed ((w text-view) row column button)
  (when (eq button :right) (let ((items (window-menu w))) (when items (show-menu items)))))

;;; What was cut or copied last.
(defvar *clipboard* "")

;;; Windows to print to

;;; A window with a stream. lines has what has been printed, the last line first, and line is the one that isn't finished, of which
;;; length characters are used. count is how many lines there are. follow is T to keep the end in view.
(defstruct (output-window (:include text-view)) (lines nil) (count 0) (line (make-string 80)) (length 0) (follow t) stream)

;;; The most lines that a window keeps.
(defvar *most-lines* 2000)

;;; Put a finished line in a window.
;;;
;;;     w     the window
;;;     line  a string, or a list of parts
(defun %add-line (w line)
  (setf (output-window-lines w) (cons line (output-window-lines w)))
  (setf (output-window-count w) (+ (output-window-count w) 1))
  (when (> (output-window-count w) (+ *most-lines* 200))
    (rplacd (nthcdr (- *most-lines* 1) (output-window-lines w)) nil)
    (setf (output-window-count w) *most-lines*)))

;;; What a window's stream does with each character.
;;;
;;;     w     the window
;;;     code  the character's code
(defun %print-code (w code)
  (without-interrupts
    (let ((line (output-window-line w)) (n (output-window-length w)))
      (cond ((eq code 10) (%add-line w (%part line 0 n)) (%set-output-window-length w 0))
            ((eq code 9) (dotimes (i (- 8 (rem n 8))) (%print-code w 32)))
            (t (when (>= n (%size line))
                 (let ((new (make-string (* 2 n)))) (dotimes (i n) (%set-byte new i (%byte line i))) (setf (output-window-line w) new) (setq line new)))
               (%set-byte line n code)
               (%set-output-window-length w (+ n 1)))))))

;;; What is after the last thing that was printed. A listener has what is being typed there.
;;;
;;;     w        the window
;;;     Returns  a string, and where the caret is in it, or NIL
(defmethod view-typed ((w output-window)) (values "" nil))

;;; How many rows a line takes.
;;;
;;;     length   how many characters it has
;;;     columns  how many fit across
(defun %rows-of (length columns) (max 1 (truncate (+ length columns -1) columns)))

;;; Fold a line into rows.
;;;
;;;     line     a string
;;;     columns  how many characters fit across
;;;     Returns  a list of strings
(defun %fold-line (line columns)
  (if (<= (length line) columns) (list line)
      (let ((l nil) (i 0) (n (length line))) (%while (< i n) (push (subseq line i (min n (+ i columns))) l) (setq i (+ i columns))) (nreverse l))))

;;; The rows of an output window. Only the lines that will be seen are folded.
;;;
;;;     w        the window
;;;     rows     how many it has
;;;     columns  how many characters across
(defmethod view-rows ((w output-window) rows columns)
  (multiple-value-bind (typed at) (view-typed w)
    (let* ((lines (output-window-lines w)) (n (output-window-length w)) (last (%concatenate (%part (output-window-line w) 0 n) typed))
           (total (%rows-of (+ (length last) (if at 1 0)) columns)) (caret nil) (all nil) (from 0))
      (when at (setq caret (cons (truncate (+ n at) columns) (rem (+ n at) columns))))
      (let ((extra (if (and at (= (rem (length last) columns) 0) (> (length last) 0)) (list "") nil)))
        (dolist (l lines) (setq total (+ total (%rows-of (length l) columns))))
        (when (output-window-follow w) (setf (text-view-top w) (max 0 (- total rows))))
        (let* ((top (text-view-top w)) (above total) (l lines))
          (setq all (append (%fold-line last columns) extra)) (setq above (- above (length all)))
          (when caret (setq caret (cons (+ above (car caret) (- top)) (cdr caret))))
          (%while (and l (> above top))
            (let ((f (%fold-line (car l) columns))) (setq above (- above (length f))) (setq all (append f all)))
            (setq l (cdr l)))
          (setq all (nthcdr (- top above) all))
          (when (> (length all) rows) (setq all (subseq all 0 rows)))
          (values all (if (and caret (>= (car caret) 0) (< (car caret) rows)) caret nil) total))))))

;;; Moving to the end of an output window makes it follow what is printed.
;;;
;;;     w    the window
;;;     top  the row that should be at the top
(defmethod scroll-to :after ((w output-window) top)
  (multiple-value-bind (rows caret total) (view-rows w (view-height w) (view-columns w))
    (setf (output-window-follow w) (>= (text-view-top w) (- total (view-height w))))))

;;; Forget what a window has shown.
;;;
;;;     w  the window
(defun empty-window (w)
  (without-interrupts (setf (output-window-lines w) nil) (setf (output-window-count w) 0) (%set-output-window-length w 0)
                      (setf (text-view-top w) 0) (setf (output-window-follow w) t))
  nil)

;;; Open a window to print to.
;;;
;;;     title    what it is called
;;;     x        its left
;;;     y        its top
;;;     width    how wide it is
;;;     height   how high it is
;;;     Returns  its stream. output-window-of gives the window
(defun open-output-window (title &key (x 200) (y 120) (width 600) (height 360))
  (let ((w (make-output-window :title title :x x :y y :width width :height height :paper #xFFFFF8)))
    (setf (output-window-stream w) (make-function-stream title :writer (lambda (code) (%print-code w code))))
    (open-window w)
    (output-window-stream w)))

;;; The listener's window

;;; A window to talk to Lisp in. typed is what is on its line and hasn't been sent, and at where the caret is. ready has the lines that
;;; have been, the first first. history has them all, the last first, and back is how far up it the arrow keys have gone.
(defstruct (listener (:include output-window)) (typed "") (at 0) ready history (back 0) thread)

;;; What is being typed goes after the prompt.
;;;
;;;     w  the listener
(defmethod view-typed ((w listener)) (values (listener-typed w) (listener-at w)))

;;; Change what is being typed.
;;;
;;;     w     the listener
;;;     text  the new text
;;;     at    where the caret goes, or its end if NIL
(defun %set-typed (w text &optional at)
  (without-interrupts (setf (listener-at w) (or at (length text))) (setf (listener-typed w) text))
  (setf (output-window-follow w) t))

;;; Put text where the caret is, as if it had been typed. Each line that ends is sent.
;;;
;;;     w     the listener
;;;     text  a string
(defun type-text (w text)
  (dotimes (i (length text))
    (let ((c (char text i)) (typed (listener-typed w)) (at (listener-at w)))
      (if (eq c #\Newline) (%send-line w)
          (%set-typed w (%concatenate (subseq typed 0 at) c (subseq typed at)) (+ at 1))))))

;;; Send what has been typed to whatever is reading.
;;;
;;;     w  the listener
(defun %send-line (w)
  (let ((line (listener-typed w)))
    (without-interrupts
      (%add-line w (%concatenate (%part (output-window-line w) 0 (output-window-length w)) line))
      (%set-output-window-length w 0)
      (setf (listener-typed w) "") (setf (listener-at w) 0) (setf (listener-back w) 0)
      (when (and (> (length line) 0) (not (equal line (car (listener-history w))))) (push line (listener-history w)))
      (setf (listener-ready w) (append (listener-ready w) (list line))))
    (setf (output-window-follow w) t)))

;;; Wait for a line.
;;;
;;;     w        the listener
;;;     Returns  the line
(defun %listener-line (w)
  (wait-until (lambda () (listener-ready w)))
  (let ((line nil)) (without-interrupts (setq line (car (listener-ready w))) (setf (listener-ready w) (cdr (listener-ready w)))) line))

;;; Go up or down the lines that were typed before.
;;;
;;;     w   the listener
;;;     by  1 for the one before, or -1
(defun %recall (w by)
  (let ((n (max 0 (min (+ (listener-back w) by) (length (listener-history w))))))
    (setf (listener-back w) n)
    (%set-typed w (if (= n 0) "" (nth (- n 1) (listener-history w))))))

;;; What each key does in a listener.
;;;
;;;     w    the listener
;;;     key  the key
(defmethod key-typed ((w listener) key)
  (let* ((typed (listener-typed w)) (at (listener-at w)) (n (length typed)))
    (cond ((and *control* (characterp key))
           (case (char-downcase key)
             (#\c (stop-thread (listener-thread w)))
             (#\v (type-text w *clipboard*))
             (#\a (%set-typed w typed 0)) (#\e (%set-typed w typed))
             (#\k (setq *clipboard* (subseq typed at)) (%set-typed w (subseq typed 0 at)))
             (#\l (empty-window w))))
          (t (case key
               (#\Newline (%send-line w))
               (#\Backspace (when (> at 0) (%set-typed w (%concatenate (subseq typed 0 (- at 1)) (subseq typed at)) (- at 1))))
               (:delete (when (< at n) (%set-typed w (%concatenate (subseq typed 0 at) (subseq typed (+ at 1))) at)))
               (:left (%set-typed w typed (max 0 (- at 1)))) (:right (%set-typed w typed (min n (+ at 1))))
               (:home (%set-typed w typed 0)) (:end (%set-typed w typed))
               (:up (%recall w 1)) (:down (%recall w -1))
               (:page-up (scroll-to w (- (text-view-top w) (view-height w) -2))) (:page-down (scroll-to w (+ (text-view-top w) (view-height w) -2)))
               (#\Escape (%set-typed w ""))
               (#\Tab (%complete w))
               (:f6 (show-error))
               ((:scroll-lock :pause) (stop-thread (listener-thread w)))
               (t (when (and (characterp key) (>= (char-code key) 32)) (type-text w (string key)))))))))

;;; Finish the name that is being typed, as far as it can only be one thing. If it could be several, show them.
;;;
;;;     w  the listener
(defun %complete (w)
  (let* ((typed (listener-typed w)) (at (listener-at w)) (from at))
    (%while (and (> from 0) (not (find (char typed (- from 1)) " ()'`\",#"))) (setq from (- from 1)))
    (let* ((start (string-upcase (subseq typed from at))) (n (length start))
           (names (if (= n 0) nil (remove-if-not (lambda (x) (and (>= (length x) n) (string= start (subseq x 0 n)))) (mapcar #'symbol-name (apropos-list start))))))
      (when names
        (let ((same (car names)))
          (dolist (x names) (%while (not (and (>= (length x) (length same)) (string= same (subseq x 0 (length same))))) (setq same (subseq same 0 (- (length same) 1)))))
          (if (> (length same) n) (type-text w (string-downcase (subseq same n)))
              (when (cdr names)
                (%add-line w (format nil "  ~{~a~^ ~}" (mapcar #'string-downcase (if (> (length names) 40) (subseq names 0 40) names)))))))))))

;;; What a listener's menu has.
;;;
;;;     w  the listener
(defmethod window-menu ((w listener))
  (list (cons "Stop what is running   Ctrl C" (lambda () (stop-thread (listener-thread w))))
        (cons "Paste   Ctrl V" (lambda () (type-text w *clipboard*)))
        (cons "Clear   Ctrl L" (lambda () (empty-window w)))
        (cons "Where it went wrong   F6" #'show-error)
        (cons "Look at the last value" (lambda () (inspect *)))
        nil
        (cons "Another listener" #'open-listener)))

;;; What a listener's thread does : read, evaluate, print, and go round again.
;;;
;;;     w  the listener
(defun %run-listener (w)
  (let* ((s (output-window-stream w)) (*terminal-io* s) (*standard-output* s) (*standard-input* s) (*error-output* s) (*query-io* s)
         (*trace-output* s) (*package* (find-package "CL-USER")))
    (%while t (catch '%stop (listen-to-user)) (fresh-line) (format t "Stopped~%"))))

;;; Start a listener's thread.
;;;
;;;     w  the listener
(defun %start-listener (w)
  (let ((x (listener-thread w))) (when (and x (thread-alive-p x) (member x *threads*)) (%set-slot x 2 (thread-id x)) (destroy-thread x)))
  (setf (listener-ready w) nil)
  (setf (listener-thread w) (start-thread (lambda () (%run-listener w)) :name (window-title w))))

;;; How many listeners there have been.
(defvar *listeners* 0)

;;; Open another listener.
;;;
;;;     Returns  its window
(defun open-listener ()
  (setq *listeners* (+ *listeners* 1))
  (let* ((k (* 30 (rem (- *listeners* 1) 8))) (title (if (= *listeners* 1) "Listener" (format nil "Listener ~d" *listeners*)))
         (w (make-listener :title title :x (+ 40 k) :y (+ 30 k) :width (min 860 (- *display-width* 80)) :height (min 560 (- *display-height* 80)))))
    (setf (output-window-stream w)
          (make-function-stream title :writer (lambda (code) (%print-code w code)) :reader (lambda () (prog1 (%listener-line w) (%set-slot (output-window-stream w) 8 t)))))
    (open-window w)
    (%start-listener w)
    w))

;;; A listener that is closed ends its thread.
;;;
;;;     w  the listener
(defmethod window-closed ((w listener)) (when (listener-thread w) (destroy-thread (listener-thread w))))

;;; A listener that was in a saved world has a new thread.
;;;
;;;     w  the listener
(defmethod window-restarted ((w listener)) (setf (listener-thread w) nil) (%start-listener w))


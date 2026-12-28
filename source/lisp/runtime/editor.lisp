;;; *******************************************************************************************
;;;
;;;     Name :      editor.lisp
;;;     Purpose :   The editor, for files, and for functions while they are in use.
;;;     Date :      27th December 2026
;;;     Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
;;;
;;; *******************************************************************************************
;;;
;;;     The text is a vector of lines, with count of them in use. A line is a string, which is never changed : a new one takes its
;;;     place. So undoing only has to keep copies of the vector.

;;; An editor. The caret is at row and column, and wanted is the column that it goes back to on longer lines. mark is where a selection
;;; started, as (row . column), or NIL. left is how many columns the text has been moved. file is a file's name, or NIL for a
;;; definition. saved is the vector as it was when it was last saved, undo and redo have earlier and later ones, and typing is T while
;;; characters are being typed one after another, which are undone together. message is shown at the bottom.
(defstruct (editor (:include text-view)) (lines (vector "")) (count 1) (row 0) (column 0) (wanted 0) mark (left 0) file changed undo redo typing
                                         (message "") search)

;;; The text

;;; One of an editor's lines.
;;;
;;;     w  the editor
;;;     i  its number, from 0
(defun %line (w i) (%slot (editor-lines w) i))

;;; The line that the caret is on.
;;;
;;;     w  the editor
(defun %this-line (w) (%line w (editor-row w)))

;;; Remember the text as it is, to be able to go back to it.
;;;
;;;     w  the editor
(defun %keep (w)
  (let ((v (make-array (editor-count w))) (lines (editor-lines w)))
    (dotimes (i (editor-count w)) (%set-slot v i (%slot lines i)))
    (setf (editor-undo w) (cons (list v (editor-row w) (editor-column w)) (editor-undo w)))
    (when (nthcdr 100 (editor-undo w)) (rplacd (nthcdr 80 (editor-undo w)) nil))
    (setf (editor-redo w) nil) (setf (editor-changed w) t)))

;;; Go back to how the text was, or forward again.
;;;
;;;     w     the editor
;;;     back  T to undo, or NIL to do it again
(defun %undo (w back)
  (let ((from (if back (editor-undo w) (editor-redo w))))
    (if (null from) (setf (editor-message w) (if back "There is nothing to undo" "There is nothing to do again"))
        (let ((now (list (subseq (editor-lines w) 0 (editor-count w)) (editor-row w) (editor-column w))) (x (car from)))
          (if back (progn (setf (editor-undo w) (cdr from)) (setf (editor-redo w) (cons now (editor-redo w))))
              (progn (setf (editor-redo w) (cdr from)) (setf (editor-undo w) (cons now (editor-undo w)))))
          (setf (editor-count w) (length (car x))) (setf (editor-lines w) (copy-seq (car x)))
          (setf (editor-mark w) nil) (setf (editor-changed w) t)
          (%move w (cadr x) (caddr x))))))

;;; Put a list of lines in place of some of an editor's.
;;;
;;;     w     the editor
;;;     from  the first line to go
;;;     to    the first to stay
;;;     new   the new lines
(defun %replace-lines (w from to new)
  (let* ((old (editor-lines w)) (n (editor-count w)) (added (length new)) (total (+ (- n (- to from)) added))
         (v (if (> total (%size old)) (make-array (* 2 total)) old)))
    (unless (eq v old) (dotimes (i from) (%set-slot v i (%slot old i))))
    (if (> (+ from added) to)
        (let ((i (- n 1)) (by (- (+ from added) to))) (%while (>= i to) (%set-slot v (+ i by) (%slot old i)) (setq i (- i 1))))
        (let ((i to) (by (- to (+ from added)))) (%while (< i n) (%set-slot v (- i by) (%slot old i)) (setq i (+ i 1)))))
    (let ((i from)) (dolist (l new) (%set-slot v i l) (setq i (+ i 1))))
    (without-interrupts (setf (editor-lines w) v) (setf (editor-count w) total))
    v))

;;; Split text at its new lines.
;;;
;;;     text     a string
;;;     Returns  a list of strings, which is never empty
(defun %split-lines (text)
  (let ((l nil) (from 0) (n (length text)))
    (dotimes (i n) (when (eq (%byte text i) 10) (push (%part text from i) l) (setq from (+ i 1))))
    (nreverse (cons (%part text from n) l))))

;;; Join lines.
;;;
;;;     l        a list of strings
;;;     Returns  a string, with a new line between each and the next
(defun %join-lines (l)
  (let ((n 0) (at 0))
    (dolist (x l) (setq n (+ n 1 (%size x))))
    (let ((s (make-string (max 0 (- n 1)))))
      (dolist (x l s)
        (dotimes (i (%size x)) (%set-byte s at (%byte x i)) (setq at (+ at 1)))
        (when (< at (- n 1)) (%set-byte s at 10) (setq at (+ at 1)))))))

;;; Some of an editor's text.
;;;
;;;     w     the editor
;;;     from  where it starts, as (row . column)
;;;     to    where it ends
(defun %text-between (w from to)
  (if (= (car from) (car to)) (subseq (%line w (car from)) (cdr from) (cdr to))
      (let ((l (list (subseq (%line w (car from)) (cdr from)))) (i (+ (car from) 1)))
        (%while (< i (car to)) (push (%line w i) l) (setq i (+ i 1)))
        (push (subseq (%line w (car to)) 0 (cdr to)) l)
        (%join-lines (nreverse l)))))

;;; All of an editor's text.
;;;
;;;     w  the editor
(defun editor-text (w) (let ((n (- (editor-count w) 1))) (%text-between w (cons 0 0) (cons n (length (%line w n))))))

;;; Put text in place of some.
;;;
;;;     w     the editor
;;;     from  where it starts, as (row . column)
;;;     to    where it ends
;;;     text  a string
(defun %replace (w from to text)
  (let* ((new (%split-lines text)) (before (subseq (%line w (car from)) 0 (cdr from))) (after (subseq (%line w (car to)) (cdr to)))
         (row (+ (car from) (length new) -1)) (column (+ (length (car (last new))) (if (cdr new) 0 (length before)))))
    (rplaca new (%concatenate before (car new)))
    (let ((end (last new))) (rplaca end (%concatenate (car end) after)))
    (%replace-lines w (car from) (+ (car to) 1) new)
    (setf (editor-mark w) nil)
    (%move w row column)))

;;; Moving

;;; Put the caret somewhere, and bring it into view.
;;;
;;;     w       the editor
;;;     row     the line. It is kept inside the text
;;;     column  and so is this
;;;     same    T to remember the column that was wanted before
(defun %move (w row column &optional same)
  (let* ((row (max 0 (min row (- (editor-count w) 1)))) (column (max 0 (min column (length (%line w row))))) (top (text-view-top w))
         (height (- (view-height w) 1)) (columns (view-columns w)) (left (editor-left w)))
    (setf (editor-row w) row) (setf (editor-column w) column)
    (unless same (setf (editor-wanted w) column))
    (when (< row top) (setf (text-view-top w) row))
    (when (>= row (+ top height)) (setf (text-view-top w) (+ (- row height) 1)))
    (when (< column (+ left 2)) (setf (editor-left w) (max 0 (- column 10))))
    (when (>= column (+ left columns -1)) (setf (editor-left w) (+ (- column columns) 10)))))

;;; Is one place in the text before another ?
;;;
;;;     a  a place, as (row . column)
;;;     b  another
(defun %place-before (a b) (or (< (car a) (car b)) (and (= (car a) (car b)) (< (cdr a) (cdr b)))))

;;; What is selected.
;;;
;;;     w        the editor
;;;     Returns  (from . to), each as (row . column), or NIL
(defun %selection (w)
  (let ((m (editor-mark w)) (c (cons (editor-row w) (editor-column w))))
    (cond ((or (null m) (equal m c)) nil) ((%place-before m c) (cons m c)) (t (cons c m)))))

;;; Where the next word starts, or the one before.
;;;
;;;     w        the editor
;;;     by       1 to go on, or -1 to go back
;;;     Returns  the column, on the same line
(defun %next-word (w by)
  (let* ((line (%this-line w)) (n (length line)) (i (editor-column w)))
    (labels ((word (i) (and (>= i 0) (< i n) (not (find (char line i) " ()'`,\"")))))
      (if (= by 1)
          (progn (%while (word i) (setq i (+ i 1))) (%while (and (< i n) (not (word i))) (setq i (+ i 1))))
          (progn (%while (and (> i 0) (not (word (- i 1)))) (setq i (- i 1))) (%while (word (- i 1)) (setq i (- i 1)))))
      i)))

;;; Lisp

;;; Where the form that a line is in starts : the last line before it that begins with a bracket.
;;;
;;;     w    the editor
;;;     row  the line
(defun %form-start (w row)
  (%while (and (> row 0) (not (and (> (length (%line w row)) 0) (eq (char (%line w row) 0) #\()))) (setq row (- row 1)))
  row)

;;; Go through text a character at a time, knowing what is a string or a comment.
;;;
;;;     w     the editor
;;;     row   the line to start with
;;;     to    the line to stop before
;;;     f     a function of a line, a column and a character, called for each bracket. It returns T to stop
(defun %each-bracket (w row to f)
  (let ((string nil))
    (block nil
      (%while (< row to)
        (let* ((line (%line w row)) (i 0) (n (%size line)))
          (%while (< i n)
            (let ((c (%byte line i)))
              (cond ((eq c 92) (setq i (+ i 1)))
                    ((eq c 34) (setq string (not string)))
                    (string nil)
                    ((eq c 59) (setq i n))
                    ((or (eq c 40) (eq c 41)) (when (funcall f row i c) (return t)))))
            (setq i (+ i 1))))
        (setq row (+ row 1))))))

;;; Things whose bodies go two spaces in from their bracket.
(defvar *body-forms* '("let" "let*" "when" "unless" "dolist" "dotimes" "lambda" "do" "do*" "case" "typecase" "ecase" "progn" "block" "labels" "flet"
                       "macrolet" "handler-case" "handler-bind" "unwind-protect" "with-lock" "without-interrupts" "multiple-value-bind" "loop"
                       "destructuring-bind" "catch" "prog1" "ignore-errors" "time"))

;;; How far in a line of Lisp should be.
;;;
;;;     w        the editor
;;;     row      the line
;;;     Returns  how many spaces
(defun %indent-of (w row)
  (let ((open nil) (start (if (= row 0) 0 (%form-start w (- row 1)))))
    (%each-bracket w start row (lambda (r i c) (if (eq c 40) (push (cons r i) open) (setq open (cdr open))) nil))
    (if (null open) 0
        (let* ((line (%line w (caar open))) (at (+ (cdar open) 1)) (end at) (n (length line)))
          (%while (and (< end n) (not (find (char line end) " ()\"'"))) (setq end (+ end 1)))
          (let* ((name (subseq line at end)) (next end))
            (%while (and (< next n) (eq (char line next) #\Space)) (setq next (+ next 1)))
            (cond ((= end at) at)
                  ((or (member name *body-forms* :test #'equal) (and (> (length name) 3) (or (equal (subseq name 0 3) "def") (equal (subseq name 0 4) "with")))) (+ at 1))
                  ((or (>= next n) (eq (char line next) #\;)) at)
                  ((find (char line (max 0 (- at 2))) "(") at)
                  (t next)))))))

;;; Move a line to where it should be.
;;;
;;;     w    the editor
;;;     row  the line
(defun %indent-line (w row)
  (let* ((line (%line w row)) (new (%concatenate (make-string (%indent-of w row)) (string-left-trim " " line))) (by (- (length new) (length line))))
    (unless (equal new line)
      (%replace-lines w row (+ row 1) (list new))
      (when (= row (editor-row w)) (%move w row (+ (editor-column w) by))))))

;;; Find the bracket that goes with the one at the caret, or before it.
;;;
;;;     w        the editor
;;;     Returns  its place as (row . column), or NIL
(defun %other-bracket (w)
  (let* ((row (editor-row w)) (column (editor-column w)) (line (%this-line w)) (n (length line)) (open nil) (found nil)
         (at (cond ((and (> column 0) (eq (char line (- column 1)) #\))) (- column 1)) ((and (< column n) (eq (char line column) #\()) column) (t nil))))
    (when at
      (%each-bracket w (%form-start w row) (min (editor-count w) (+ row 200))
        (lambda (r i c)
          (if (eq c 40) (progn (push (cons r i) open) nil)
              (let ((o (car open)))
                (setq open (cdr open))
                (cond ((and (= r row) (= i at)) (setq found o) t)
                      ((and o (= (car o) row) (= (cdr o) at)) (setq found (cons r i)) t)
                      (t nil)))))))
    found))

;;; The form that the caret is in, or is after.
;;;
;;;     w        the editor
;;;     Returns  its text
(defun %this-form (w)
  (let* ((from (%form-start w (editor-row w))) (depth 0) (end nil))
    (%each-bracket w from (editor-count w) (lambda (r i c) (setq depth (+ depth (if (eq c 40) 1 -1))) (when (= depth 0) (setq end (cons r (+ i 1))) t)))
    (%text-between w (cons from 0) (or end (let ((n (- (editor-count w) 1))) (cons n (length (%line w n))))))))

;;; Run some of an editor's text, in a thread. What it prints goes to a listener, and its value is shown at the bottom.
;;;
;;;     w     the editor
;;;     text  the text
(defun %run-text (w text)
  (setf (editor-message w) "Running")
  (let* ((l (find-if #'listener-p *windows*)) (s (if l (output-window-stream l) *terminal-io*)))
    (start-thread
      (lambda ()
        (let ((*standard-output* s) (*package* (find-package "CL-USER")) (value nil))
          (handler-case (handler-bind ((error (lambda (c) (%note-error c))))
                          (setq value (%load-text text))
                          (setf (editor-message w) (%concatenate (code-char 13) " " (%short value))))
            (error (c) (setf (editor-message w) (%concatenate "Error : " (report c) "    (F6 shows where)"))))))
      :name "Editor")))

;;; Drawing

;;; Split a line of Lisp into parts with colours : comments, strings, names with a colon, and the rest.
;;;
;;;     line     the line
;;;     Returns  a list of (text ink)
(defun %colour-line (line)
  (let ((parts nil) (n (length line)) (i 0) (from 0))
    (labels ((end (to) (when (> to from) (push (list (subseq line from to) nil) parts)))
             (part (to ink) (end i) (push (list (subseq line i to) ink) parts) (setq i to) (setq from to)))
      (%while (< i n)
        (let ((c (char line i)))
          (cond ((eq c #\;) (part n #x408050))
                ((eq c #\") (let ((j (+ i 1))) (%while (and (< j n) (not (eq (char line j) #\"))) (setq j (+ j (if (eq (char line j) #\\) 2 1)))) (part (min n (+ j 1)) #x905020)))
                ((and (eq c #\#) (< (+ i 1) n) (eq (char line (+ i 1)) #\\)) (setq i (min n (+ i 3))))
                ((and (eq c #\:) (or (= i 0) (find (char line (- i 1)) " ('")))
                 (let ((j i)) (%while (and (< j n) (not (find (char line j) " )("))) (setq j (+ j 1))) (part j #x7040A0)))
                (t (setq i (+ i 1))))))
      (end n))
    (nreverse parts)))

;;; Give some columns of a row another paper.
;;;
;;;     row      a list of parts
;;;     from     the first column
;;;     to       the first that is as it was
;;;     paper    the colour
(defun %mark-row (row from to paper)
  (let ((l nil) (x 0))
    (dolist (p row (nreverse l))
      (let* ((s (car p)) (n (length s)) (a (max 0 (min n (- from x)))) (b (max a (min n (- to x)))))
        (when (> a 0) (push (list (subseq s 0 a) (cadr p) (caddr p)) l))
        (when (> b a) (push (list (subseq s a b) (cadr p) paper) l))
        (when (< b n) (push (list (subseq s b) (cadr p) (caddr p)) l))
        (setq x (+ x n))))))

;;; Take columns off the left of a row.
;;;
;;;     row  a list of parts
;;;     n    how many
(defun %move-row (row n)
  (%while (and row (> n 0))
    (let ((size (length (caar row))))
      (if (<= size n) (progn (setq n (- n size)) (setq row (cdr row)))
          (progn (setq row (cons (cons (subseq (caar row) n) (cdar row)) (cdr row))) (setq n 0)))))
  row)

;;; What an editor shows : its lines, and one at the bottom about them.
;;;
;;;     w        the editor
;;;     rows     how many can be seen
;;;     columns  how many characters across
(defmethod view-rows ((w editor) rows columns)
  (let* ((n (editor-count w)) (top (text-view-top w)) (l nil) (i top) (left (editor-left w)) (selected (%selection w)) (other (%other-bracket w)))
    (dotimes (k (- rows 1))
      (if (>= i n) (push "" l)
          (let* ((line (%line w i)) (row (%colour-line line)))
            (when (and other (= (car other) i)) (setq row (%mark-row row (cdr other) (+ (cdr other) 1) #xC8E0A0)))
            (when (and selected (>= i (caar selected)) (<= i (cadr selected)))
              (setq row (%mark-row (append row (if (< i (cadr selected)) (list (list " ")) nil)) (if (= i (caar selected)) (cdar selected) 0)
                                   (if (= i (cadr selected)) (cddr selected) (+ (length line) 1)) #xB8D0F0)))
            (push (%cut-row (%move-row row left) columns) l)))
      (setq i (+ i 1)))
    (push (%cut-row (list (list (%pad-to (format nil " ~a~a   line ~d of ~d, ~d   ~a" (or (editor-file w) "A definition") (if (editor-changed w) ", changed" "")
                                                 (+ (editor-row w) 1) n (+ (editor-column w) 1) (editor-message w)) columns)
                                #xFFFFFF #x607890)) columns) l)
    (values (nreverse l)
            (if (and (>= (editor-row w) top) (< (editor-row w) (+ top rows -1))) (cons (- (editor-row w) top) (- (editor-column w) left)) nil)
            (+ n 1))))

;;; What the user does

;;; Put text in, in place of what is selected.
;;;
;;;     w     the editor
;;;     text  a string
(defun %insert (w text)
  (let ((s (%selection w)) (here (cons (editor-row w) (editor-column w))))
    (if s (%replace w (car s) (cdr s) text) (%replace w here here text))))

;;; Copy what is selected.
;;;
;;;     w    the editor
;;;     cut  T to take it out as well
(defun %copy (w cut)
  (let ((s (%selection w)))
    (when s (setq *clipboard* (%text-between w (car s) (cdr s))) (when cut (%keep w) (%insert w "")))))

;;; Find some text after the caret, or from the start if there is no more.
;;;
;;;     w     the editor
;;;     text  what to find
(defun %find-text (w text)
  (setf (editor-search w) text)
  (let ((n (editor-count w)) (row (editor-row w)) (from (editor-column w)) (found nil))
    (dotimes (i (+ n 1))
      (let* ((line (string-downcase (%line w row))) (at (if (<= from (length line)) (search (string-downcase text) line :start2 from) nil)))
        (when at (setq found t) (%move w row (+ at (length text))) (setf (editor-mark w) (cons row at)) (return nil)))
      (setq from 0) (setq row (mod (+ row 1) n)))
    (setf (editor-message w) (if found "" (%concatenate "There is no " text)))))

;;; Write the text to its file. A definition is run instead, as that is where it is kept.
;;;
;;;     w  the editor
(defun %save-editor (w)
  (cond ((editor-file w) (write-file (editor-file w) (%concatenate (string-right-trim (string #\Newline) (editor-text w)) (code-char 10)))
                         (setf (editor-changed w) nil) (setf (editor-message w) "Saved"))
        (t (%run-text w (editor-text w)) (setf (editor-changed w) nil))))

;;; What each key does. compatibility with other editors was chosen : Ctrl with C, X, V, Z, S, F and A.
;;;
;;;     w    the editor
;;;     key  the key
(defmethod key-typed ((w editor) key)
  (let* ((row (editor-row w)) (column (editor-column w)) (line (%this-line w)) (n (length line)) (page (- (view-height w) 3)) (typing (editor-typing w))
         (goes (member key '(:up :down :left :right :home :end :page-up :page-down))))
    (setf (editor-typing w) nil)
    (when goes
      (if *shift* (unless (editor-mark w) (setf (editor-mark w) (cons row column))) (setf (editor-mark w) nil)))
    (if (and *control* (characterp key))
        (case (char-downcase key)
          (#\c (%copy w nil)) (#\x (%copy w t)) (#\v (%keep w) (%insert w *clipboard*))
          (#\z (if *shift* (%undo w nil) (%undo w t))) (#\y (%undo w nil))
          (#\a (setf (editor-mark w) (cons 0 0)) (%move w (editor-count w) 100000))
          (#\s (%save-editor w)) (#\e (%run-text w (%this-form w)))
          (#\f (ask "Find" (or (editor-search w) "") (lambda (text) (%find-text w text)))))
        (case key
          (:up (%move w (- row 1) (editor-wanted w) t)) (:down (%move w (+ row 1) (editor-wanted w) t))
          (:page-up (%move w (- row page) (editor-wanted w) t)) (:page-down (%move w (+ row page) (editor-wanted w) t))
          (:left (cond (*control* (%move w row (%next-word w -1))) ((> column 0) (%move w row (- column 1))) ((> row 0) (%move w (- row 1) 100000))))
          (:right (cond (*control* (%move w row (%next-word w 1))) ((< column n) (%move w row (+ column 1))) ((< row (- (editor-count w) 1)) (%move w (+ row 1) 0))))
          (:home (if *control* (%move w 0 0) (let ((i (- n (length (string-left-trim " " line))))) (%move w row (if (= column i) 0 i)))))
          (:end (%move w (if *control* (editor-count w) row) 100000))
          (#\Newline (%keep w) (%insert w (string #\Newline)) (%indent-line w (editor-row w)))
          (#\Tab (%keep w)
           (let ((s (%selection w))) (if s (let ((i (caar s))) (%while (<= i (cadr s)) (%indent-line w i) (setq i (+ i 1)))) (%indent-line w row))))
          (#\Backspace (%keep w)
           (cond ((%selection w) (%insert w "")) ((> column 0) (%replace w (cons row (- column 1)) (cons row column) ""))
                 ((> row 0) (%replace w (cons (- row 1) (length (%line w (- row 1)))) (cons row 0) ""))))
          (:delete (%keep w)
           (cond ((%selection w) (%insert w "")) ((< column n) (%replace w (cons row column) (cons row (+ column 1)) ""))
                 ((< row (- (editor-count w) 1)) (%replace w (cons row column) (cons (+ row 1) 0) ""))))
          (:f3 (when (editor-search w) (%find-text w (editor-search w))))
          (:f5 (%run-text w (editor-text w))) (:f6 (show-error))
          (#\Escape (setf (editor-mark w) nil) (setf (editor-message w) ""))
          (t (when (and (characterp key) (>= (char-code key) 32))
               (unless (and typing (null (editor-mark w))) (%keep w))
               (%insert w (string key)) (setf (editor-typing w) t)))))))

;;; A click puts the caret there. With Shift, or if the mouse is pulled along, it selects.
;;;
;;;     w       the editor
;;;     row     which row that can be seen
;;;     column  how many characters across
;;;     button  :left or :right
(defmethod view-pressed ((w editor) row column button)
  (if (eq button :right) (show-menu (window-menu w))
      (progn (when *shift* (unless (editor-mark w) (setf (editor-mark w) (cons (editor-row w) (editor-column w)))))
             (%move w (+ row (text-view-top w)) (+ column (editor-left w)))
             (setf (editor-typing w) nil)
             (unless *shift* (setf (editor-mark w) (cons (editor-row w) (editor-column w)))))))

;;; Pull the mouse along to select.
;;;
;;;     w  the editor
;;;     x  how far across
;;;     y  how far down
(defmethod mouse-dragged ((w editor) x y)
  (%move w (+ (floor (- y 2) (text-view-cell-height w)) (text-view-top w)) (+ (round (- x 4) (text-view-cell-width w)) (editor-left w))))

;;; What an editor's menu has.
;;;
;;;     w  the editor
(defmethod window-menu ((w editor))
  (append
    (list (cons "Run this form   Ctrl E" (lambda () (%run-text w (%this-form w)))) (cons "Run it all   F5" (lambda () (%run-text w (editor-text w))))
          (cons "Where it went wrong   F6" #'show-error) nil
          (cons "Cut   Ctrl X" (lambda () (%copy w t))) (cons "Copy   Ctrl C" (lambda () (%copy w nil))) (cons "Paste   Ctrl V" (lambda () (%keep w) (%insert w *clipboard*)))
          (cons "Undo   Ctrl Z" (lambda () (%undo w t))) nil
          (cons "Find   Ctrl F" (lambda () (ask "Find" (or (editor-search w) "") (lambda (text) (%find-text w text))))))
    (if (editor-file w) (list (cons "Save   Ctrl S" (lambda () (%save-editor w)))) nil)
    (list (cons "Save as" (lambda () (ask "The file's name" (or (editor-file w) "/lisp-machine/") (lambda (name) (setf (editor-file w) name) (name-window w (%concatenate "Editor : " name)) (%save-editor w))))))))

;;; Open an editor with some text.
;;;
;;;     title    what to call it
;;;     text     the text
;;;     file     the file that it is, or NIL
;;;     Returns  the window
(defun %open-editor (title text file)
  (let* ((l (mapcar (lambda (x) (string-right-trim (list (code-char 13)) (%without-tabs x))) (%split-lines text))) (k (* 24 (rem (length *windows*) 6))))
    (open-window (make-editor :title title :lines (coerce l 'vector) :count (length l) :file file :x (+ 300 k) :y (+ 60 k)
                              :width (min 900 (- *display-width* 60)) :height (min 600 (- *display-height* 60))))))

;;; A line with spaces for its tabs.
;;;
;;;     s  the line
(defun %without-tabs (s)
  (if (not (find #\Tab s)) s
      (let ((l nil) (n 0)) (dotimes (i (length s)) (let ((c (char s i))) (if (eq c #\Tab) (dotimes (k (- 8 (rem n 8))) (push #\Space l) (incf n)) (progn (push c l) (incf n))))) (coerce (nreverse l) 'string))))

;;; Edit a file, or a function or anything else that has been defined. When a definition is run again, whatever uses it changes at once.
;;;
;;;     what     a file's name, as a string, or a symbol
;;;     Returns  the window, or NIL if there is nothing to edit
(defun edit (&optional (what nil given))
  (cond ((not given) (%open-editor "Editor" "" nil))
        ((stringp what) (%open-editor (%concatenate "Editor : " what) (if (probe-file what) (read-file what) "") what))
        ((get what '%source) (%open-editor (format nil "Editor : ~a" (string-downcase (symbol-name what)))
                                           (%join-lines (mapcan (lambda (x) (list (cdr x) "")) (reverse (get what '%source)))) nil))
        (t (notify (format nil "~a isn't something that you have defined." what)) nil)))

;;; *******************************************************************************************
;;;
;;;     Name :      windows.lisp
;;;     Purpose :   Windows, the mouse, menus, and what is drawn in them.
;;;     Date :      27th December 2026
;;;     Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
;;;
;;; *******************************************************************************************
;;;
;;;     A window doesn't keep its picture. When part of it comes into view, paint is called to draw it again, and only that part is
;;;     changed. So a program says what is in its window with a method for paint, and what it does with methods for key-typed,
;;;     mouse-pressed and the others. A thread of its own takes the events, one at a time, and calls them.

;;; A window. x, y, width and height are all of it, with its frame. visible is the region of it that can be seen, and clip is the part
;;; of that inside the frame, as a vector. fresh is T if it has moved, so that all of it is drawn again. paper is the colour that it is
;;; cleared to, or NIL if paint draws every pixel. framed is NIL for a menu, and the desktop.
(defstruct window (title "Window") (x 100) (y 100) (width 400) (height 300) visible (clip (vector)) (fresh t) (paper #xFFFFF8) (framed t) open)

;;; Every open window, the top one first. The desktop isn't one.
(defvar *windows* nil)

;;; What is behind all of the windows.
(defvar *desktop* nil)

;;; While paint is called, the region that has to be drawn, as a vector. Otherwise NIL.
(defvar *painting* nil)

;;; What has hold of the mouse : a function of what happened (:moved, :released or :pressed) and where, or NIL.
(defvar *grab* nil)

;;; T while a Control key is down, for key-typed and the mouse's methods.
(defvar *control* nil)

;;; T while a Shift key is down.
(defvar *shift* nil)

;;; T while an Alt key is down.
(defvar *alt* nil)

;;; T if Caps Lock is on.
(defvar *caps-lock* nil)

;;; How high a title is, in pixels.
(defvar *title-height* 24)

;;; The colours that the system draws with, by name.
(defvar *theme* (list :desktop #x35506B :title #x2F5D8C :title-text #xFFFFFF :other-title #xB4BEC8 :other-text #x404850 :frame #x203040
                      :menu #xF4F6F8 :chosen #x2F5D8C :chosen-text #xFFFFFF :ink #x202428 :bar #xE2E6EA :thumb #x9AA8B6))

;;; One of the system's colours.
;;;
;;;     name  what it is for
(defun %theme (name) (getf *theme* name))

;;; A window looks like #<LISTENER "Listener">.
(defmethod print-object ((w window) to) (format to "#<~a ~s>" (type-of w) (window-title w)) w)

;;; Where things are

;;; Where the inside of a window is on the display.
;;;
;;;     w        the window
;;;     Returns  a rectangle
(defun %inside (w)
  (if (window-framed w)
      (list (+ (window-x w) 1) (+ (window-y w) *title-height*) (- (window-width w) 2) (- (window-height w) *title-height* 1))
      (list (window-x w) (window-y w) (window-width w) (window-height w))))

;;; All of a window, as a rectangle on the display.
;;;
;;;     w  the window
(defun %outside (w) (list (window-x w) (window-y w) (window-width w) (window-height w)))

;;; How wide a window is inside its frame, in pixels.
;;;
;;;     w  the window
(defun inside-width (w) (if (window-framed w) (- (window-width w) 2) (window-width w)))

;;; How high a window is inside its frame, in pixels.
;;;
;;;     w  the window
(defun inside-height (w) (if (window-framed w) (- (window-height w) *title-height* 1) (window-height w)))

;;; Is a point in a rectangle ?
;;;
;;;     r  the rectangle
;;;     x  how far across
;;;     y  how far down
(defun %is-in (r x y) (and (>= x (car r)) (>= y (cadr r)) (< x (+ (car r) (caddr r))) (< y (+ (cadr r) (cadddr r)))))

;;; Drawing in a window. Positions are from the top left of its inside

;;; Draw in a window : a vector whose first two numbers are a position in it.
;;;
;;;     w          the window
;;;     operation  the device's number
;;;     v          the numbers
;;;     data       a string, or NIL
(defun %draw-in (w operation v data)
  (%set-slot v 0 (+ (%slot v 0) (window-x w) (if (window-framed w) 1 0)))
  (%set-slot v 1 (+ (%slot v 1) (window-y w) (if (window-framed w) *title-height* 0)))
  (%draw (or *painting* (window-clip w)) operation v data)
  nil)

;;; Fill a rectangle.
;;;
;;;     w        the window
;;;     x        its left
;;;     y        its top
;;;     width    how wide it is
;;;     height   how high it is
;;;     c        the colour
(defun fill-rectangle (w x y width height c) (%draw-in w 4 (vector x y width height (%colour c)) nil))

;;; Mix a colour with what is in a rectangle.
;;;
;;;     w        the window
;;;     x        its left
;;;     y        its top
;;;     width    how wide it is
;;;     height   how high it is
;;;     c        the colour
;;;     amount   how much of it, from 0 to 1
(defun blend-rectangle (w x y width height c amount) (%draw-in w 5 (vector x y width height (%colour c) (round (* amount 256))) nil))

;;; Draw the edges of a rectangle, one pixel wide.
;;;
;;;     w        the window
;;;     x        its left
;;;     y        its top
;;;     width    how wide it is
;;;     height   how high it is
;;;     c        the colour
(defun draw-rectangle (w x y width height c)
  (fill-rectangle w x y width 1 c) (fill-rectangle w x (+ y height -1) width 1 c)
  (fill-rectangle w x y 1 height c) (fill-rectangle w (+ x width -1) y 1 height c))

;;; Draw a line, one pixel wide.
;;;
;;;     w    the window
;;;     x    where it starts
;;;     y    and how far down
;;;     x2   where it ends
;;;     y2   and how far down
;;;     c    the colour
(defun draw-line (w x y x2 y2 c)
  (let ((inside (%inside w))) (%draw-in w 9 (vector x y (+ x2 (car inside)) (+ y2 (cadr inside)) (%colour c)) nil)))

;;; Write some text.
;;;
;;;     w        the window
;;;     x        its left
;;;     y        its top
;;;     text     a string
;;;     font     the font's name
;;;     c        its colour
;;;     paper    the colour behind it, or NIL to leave what is there
;;;     Returns  how far across the next would go
(defun draw-text (w x y text &key (font :mono) (colour :black) paper)
  (let ((n (%font font)))
    (%draw-in w 8 (vector x y n (%colour colour) (if paper (%colour paper) -1) 0 (length text)) text)
    (+ x (text-width text font))))

;;; Draw a circle.
;;;
;;;     w        the window
;;;     x        its middle
;;;     y        and how far down
;;;     radius   how big it is
;;;     c        the colour
;;;     filled   T to fill it, or NIL for only its edge
(defun draw-circle (w x y radius c &key filled)
  (if filled
      (do ((dy (- radius) (+ dy 1))) ((> dy radius))
        (let ((dx (isqrt (- (* radius radius) (* dy dy))))) (fill-rectangle w (- x dx) (+ y dy) (+ dx dx 1) 1 c)))
      (let* ((n (max 12 (min 60 radius))) (px (+ x radius)) (py y))
        (dotimes (i n)
          (let* ((a (/ (* 2 pi (+ i 1)) n)) (nx (+ x (round (* radius (cos a))))) (ny (+ y (round (* radius (sin a))))))
            (draw-line w px py nx ny c) (setq px nx) (setq py ny))))))

;;; Draw a picture.
;;;
;;;     w        the window
;;;     x        its left
;;;     y        its top
;;;     width    how wide it is
;;;     height   how high it is
;;;     pixels   a string, or bytes : red, green and blue for each pixel, a line at a time
(defun draw-picture (w x y width height pixels) (%draw-in w 10 (vector x y width height (* width 3) 0) pixels))

;;; Fill the inside of a window with its paper.
;;;
;;;     w  the window
(defun clear-window (w) (fill-rectangle w 0 0 (inside-width w) (inside-height w) (or (window-paper w) #xFFFFFF)))

;;; What a window does. These are the methods for one that does nothing, and other kinds have their own

;;; Draw what is in a window. It has been cleared, unless its paper is NIL. Only the part that is needed is changed.
;;;
;;;     w  the window
(defmethod paint ((w window)) nil)

;;; A key has been typed. *control*, *shift* and *alt* say what was held.
;;;
;;;     w    the window
;;;     key  a character, or a name such as :up, :home or :f1
(defmethod key-typed ((w window) key) nil)

;;; A button of the mouse has gone down. The right one usually shows the window's menu.
;;;
;;;     w       the window
;;;     x       how far across, inside it
;;;     y       how far down
;;;     button  :left or :right
(defmethod mouse-pressed ((w window) x y button) (when (eq button :right) (let ((items (window-menu w))) (when items (show-menu items)))))

;;; The mouse has moved with the left button down, since it was pressed in this window.
;;;
;;;     w  the window
;;;     x  how far across, inside it, which can be outside
;;;     y  how far down
(defmethod mouse-dragged ((w window) x y) nil)

;;; The left button has come up, after it was pressed in this window.
;;;
;;;     w  the window
;;;     x  how far across, inside it, which can be outside
;;;     y  how far down
(defmethod mouse-released ((w window) x y) nil)

;;; The wheel has been turned over a window.
;;;
;;;     w       the window
;;;     clicks  how far, more than 0 for away from you
(defmethod wheel-turned ((w window) clicks) nil)

;;; What the right button shows.
;;;
;;;     w        the window
;;;     Returns  a list of (text . function), and NIL for a line across. The functions have no arguments
(defmethod window-menu ((w window)) nil)

;;; A window has a new size. It will be painted after this.
;;;
;;;     w  the window
(defmethod window-resized ((w window)) nil)

;;; A window has been closed.
;;;
;;;     w  the window
(defmethod window-closed ((w window)) nil)

;;; The machine has started from a world that was saved with this window open.
;;;
;;;     w  the window
(defmethod window-restarted ((w window)) nil)

;;; Called between events, many times a second, for a window that shows something that changes.
;;;
;;;     w  the window
(defmethod window-update ((w window)) nil)

;;; Frames

;;; Draw a window's frame and title, in the region that is being painted.
;;;
;;;     w     the window
;;;     clip  the region as a vector
(defun %draw-frame (w clip)
  (let* ((x (window-x w)) (y (window-y w)) (width (window-width w)) (height (window-height w)) (top (eq w (car *windows*)))
         (back (%theme (if top :title :other-title))) (ink (%theme (if top :title-text :other-text))) (frame (%theme :frame))
         (title (window-title w)))
    (labels ((box (x y width height c) (%draw clip 4 (vector x y width height c) nil))
             (words (x text font) (%draw clip 8 (vector x (+ y 3) (%font font) ink back 0 (length text)) text)))
      (box x y width 1 frame) (box x (+ y height -1) width 1 frame) (box x y 1 height frame) (box (+ x width -1) y 1 height frame)
      (box (+ x 1) (+ y 1) (- width 2) (- *title-height* 2) back)
      (box (+ x 1) (+ y *title-height* -1) (- width 2) 1 frame)
      (%while (and (> (length title) 0) (> (text-width title :title) (- width 50))) (setq title (subseq title 0 (- (length title) 1))))
      (words (+ x 8) title :title)
      (words (+ x width -20) (string (code-char 1)) :title))))

;;; Draw a window, or some of it.
;;;
;;;     w       the window
;;;     region  what has to be drawn. The rest isn't touched
(defun %paint (w region)
  (when region
    (when (window-framed w)
      (let ((frame (%region-minus region (list (%inside w))))) (when frame (%draw-frame w (%region-vector frame)))))
    (let ((inside (%region-in region (%inside w))))
      (when inside
        (let ((*painting* (%region-vector inside)))
          (when (window-paper w) (clear-window w))
          (paint w)
          (when (and (window-framed w) (eq w (car *windows*))) (%draw-grip w)))))))

;;; Draw the corner that changes a window's size.
;;;
;;;     w  the window
(defun %draw-grip (w)
  (let ((x (inside-width w)) (y (inside-height w)))
    (dolist (i '(4 8 12)) (draw-line w (- x i) (- y 1) (- x 1) (- y i) (%theme :thumb)))))

;;; Draw all of the inside of a window again.
;;;
;;;     w  the window
(defun repaint (w) (when (window-open w) (%paint w (%region-in (window-visible w) (%inside w)))))

;;; Work out what can be seen of every window, after one has moved, and draw what couldn't be before.
(defun %arrange ()
  (let ((above nil))
    (dolist (w (append *windows* (list *desktop*)))
      (let* ((r (%outside w)) (now (%region-in (%region-minus (list r) above) (list 0 0 *display-width* *display-height*)))
             (new (if (window-fresh w) now (%region-minus now (window-visible w)))))
        (setf (window-visible w) now)
        (setf (window-clip w) (%region-vector (%region-in now (%inside w))))
        (setf (window-fresh w) nil)
        (push r above)
        (%paint w new)))))

;;; Draw a window's frame again, because it is on top now, or isn't.
;;;
;;;     w  the window, or NIL
(defun %reframe (w)
  (when (and w (window-framed w) (window-open w))
    (%draw-frame w (%region-vector (%region-minus (window-visible w) (list (%inside w)))))))

;;; What windows can do

;;; Open a window, on top of the others.
;;;
;;;     w        the window
;;;     Returns  the window
(defun open-window (w)
  (let ((was (car *windows*)))
    (unless (window-open w)
      (setf (window-open w) t) (setf (window-fresh w) t)
      (without-interrupts (push w *windows*))
      (%arrange) (%reframe was))
    w))

;;; Close a window.
;;;
;;;     w        the window
;;;     Returns  NIL
(defun close-window (w)
  (when (window-open w)
    (without-interrupts (setq *windows* (remove w *windows*)))
    (setf (window-open w) nil) (setf (window-clip w) (vector)) (setf (window-visible w) nil)
    (%arrange) (%reframe (car *windows*))
    (window-closed w))
  nil)

;;; Put a window on top of the others. What is typed goes to it.
;;;
;;;     w  the window
(defun raise-window (w)
  (let ((was (car *windows*)))
    (unless (or (eq was w) (not (window-open w)))
      (without-interrupts (setq *windows* (cons w (remove w *windows*))))
      (%arrange) (%reframe was) (%reframe w))
    w))

;;; Put a window behind the others.
;;;
;;;     w  the window
(defun lower-window (w)
  (when (and (window-open w) (cdr *windows*))
    (without-interrupts (setq *windows* (append (remove w *windows*) (list w))))
    (%arrange) (%reframe w) (%reframe (car *windows*)))
  w)

;;; Move a window, or change its size. It is kept where its title can be reached.
;;;
;;;     w       the window
;;;     x       its left
;;;     y       its top
;;;     width   how wide it is, with its frame
;;;     height  how high it is
(defun shape-window (w x y &optional (width (window-width w)) (height (window-height w)))
  (let ((width (max 80 width)) (height (max 60 height)) (sized nil))
    (setq sized (not (and (= width (window-width w)) (= height (window-height w)))))
    (without-interrupts
      (setf (window-x w) (max (- 60 width) (min x (- *display-width* 60))))
      (setf (window-y w) (max 0 (min y (- *display-height* *title-height*))))
      (setf (window-width w) width) (setf (window-height w) height) (setf (window-fresh w) t))
    (when sized (window-resized w))
    (when (window-open w) (%arrange))
    w))

;;; Change a window's title.
;;;
;;;     w      the window
;;;     title  a string
(defun name-window (w title) (setf (window-title w) title) (%reframe w) title)

;;; Menus

;;; A menu. items is a list of (text . function), and NIL for a line. chosen is the number of the one that is under the mouse. moved is
;;; T once the mouse has been to an item, so that letting go of the button chooses. pulled is T once the mouse has
;;; been moved from where it was when the menu was shown.
(defstruct (popup-menu (:include window)) items chosen moved pulled)

;;; How high each of a menu's items is, in pixels.
(defvar *item-height* 24)

;;; Show a menu where the mouse is. What it does is done after the menu has gone.
;;;
;;;     items  a list of (text . function), and NIL for a line across
;;;     x      its left, if it isn't to be where the mouse is
;;;     y      its top
(defun show-menu (items &optional (x *mouse-x*) (y *mouse-y*))
  (let* ((width (+ 32 (reduce #'max (mapcar (lambda (i) (if i (text-width (car i)) 0)) items) :initial-value 60)))
         (height (+ 2 (* *item-height* (length items))))
         (m (make-popup-menu :items items :framed nil :paper nil :width width :height height :x (max 0 (min x (- *display-width* width)))
                       :y (max 0 (min y (- *display-height* height))))))
    (open-window m)
    (let ((from-x *mouse-x*) (from-y *mouse-y*))
      (setq *grab* (lambda (what x y)
                     (when (or (> (abs (- x from-x)) 4) (> (abs (- y from-y)) 4)) (setf (popup-menu-pulled m) t))
                     (%menu-mouse m what (- x (window-x m)) (- y (window-y m))))))
    m))

;;; Draw a menu's item.
;;;
;;;     m  the menu
;;;     i  its number
(defun %draw-item (m i)
  (let* ((item (nth i (popup-menu-items m))) (chosen (and item (eql i (popup-menu-chosen m)))) (y (+ 1 (* i *item-height*)))
         (paper (%theme (if chosen :chosen :menu))))
    (fill-rectangle m 1 y (- (window-width m) 2) *item-height* paper)
    (if item (draw-text m 16 (+ y 3) (car item) :font :sans :colour (%theme (if chosen :chosen-text :ink)) :paper paper)
        (fill-rectangle m 8 (+ y 12) (- (window-width m) 16) 1 (%theme :thumb)))))

;;; Draw a menu.
;;;
;;;     m  the menu
(defmethod paint ((m popup-menu))
  (draw-rectangle m 0 0 (window-width m) (window-height m) (%theme :frame))
  (dotimes (i (length (popup-menu-items m))) (%draw-item m i)))

;;; Choose another of a menu's items.
;;;
;;;     m  the menu
;;;     i  its number, or NIL for none
(defun %choose-item (m i)
  (let ((was (popup-menu-chosen m)))
    (unless (eql i was)
      (setf (popup-menu-chosen m) i)
      (when was (%draw-item m was)) (when i (%draw-item m i)))))

;;; Close a menu, and do what was chosen.
;;;
;;;     m  the menu
;;;     i  the number of the item, or NIL for none
(defun %finish-menu (m i)
  (setq *grab* nil)
  (close-window m)
  (when (and i (nth i (popup-menu-items m))) (funcall (cdr (nth i (popup-menu-items m))))))

;;; What a menu does with the mouse. It can be pulled down with the button held, or clicked.
;;;
;;;     m     the menu
;;;     what  :moved, :pressed or :released
;;;     x     how far across the menu
;;;     y     how far down
(defun %menu-mouse (m what x y)
  (let ((i (if (and (>= x 0) (< x (window-width m)) (>= y 1) (< y (- (window-height m) 1))) (truncate (- y 1) *item-height*) nil)))
    (case what
      (:moved (when (popup-menu-pulled m) (when i (setf (popup-menu-moved m) t)) (%choose-item m i)))
      (:pressed (if i (progn (setf (popup-menu-moved m) t) (%choose-item m i)) (%finish-menu m nil)))
      (:released (cond ((and i (popup-menu-moved m) (nth i (popup-menu-items m))) (%finish-menu m i))
                       ((popup-menu-moved m) (unless i (%finish-menu m nil))))))))

;;; A menu can be used with the arrow keys, Return and Escape.
;;;
;;;     m    the menu
;;;     key  as for any window
(defmethod key-typed ((m popup-menu) key)
  (case key
    (:down (%next-item m 1)) (:up (%next-item m -1))
    (#\Newline (%finish-menu m (popup-menu-chosen m)))
    (#\Escape (%finish-menu m nil))))

;;; Go to the next item that isn't a line.
;;;
;;;     m   the menu
;;;     by  1 to go down, or -1
(defun %next-item (m by)
  (let* ((n (length (popup-menu-items m))) (i (mod (+ (or (popup-menu-chosen m) (if (> by 0) -1 0)) by) n)))
    (%while (null (nth i (popup-menu-items m))) (setq i (mod (+ i by) n)))
    (%choose-item m i)))

;;; The desktop

;;; What is behind the windows.
(defstruct (desktop-window (:include window)))

;;; What the desktop's menu has, as (text . function). Programs can add to it with add-to-menu.
(defvar *main-menu* nil)

;;; Add something to the desktop's menu, in place of anything with the same text.
;;;
;;;     text  what it is called
;;;     f     a function with no arguments
(defun add-to-menu (text f)
  (let ((was (assoc text *main-menu* :test #'equal)))
    (if was (rplacd was f) (setq *main-menu* (append *main-menu* (list (cons text f)))))
    text))

;;; The desktop's menu.
;;;
;;;     w  the desktop
(defmethod window-menu ((w desktop-window)) *main-menu*)

;;; What the right button shows on a title.
;;;
;;;     w  the window
(defun %title-menu (w)
  (list (cons "Close" (lambda () (close-window w)))
        (cons "To the back" (lambda () (lower-window w)))
        (cons "As big as the display" (lambda () (shape-window w 0 0 *display-width* *display-height*)))
        (cons "Half as big" (lambda () (shape-window w (window-x w) (window-y w) (truncate *display-width* 2) (truncate *display-height* 2))))))

;;; Events

;;; Where the mouse is on the display.
(defvar *mouse-x* 0)

;;; And how far down.
(defvar *mouse-y* 0)

;;; The window that is at a place.
;;;
;;;     x        how far across the display
;;;     y        how far down
;;;     Returns  the window, or the desktop
(defun window-at (x y) (or (dolist (w *windows* nil) (when (%is-in (%outside w) x y) (return w))) *desktop*))

;;; Follow the mouse with an outline, until the button comes up, and then do something with it.
;;;
;;;     f     a function of how far the mouse has moved, across and down, that returns the outline as a rectangle
;;;     done  a function of that rectangle, which is called at the end
(defun %drag (f done)
  (let ((x0 *mouse-x*) (y0 *mouse-y*) (r nil))
    (setq *grab* (lambda (what x y)
                   (setq r (funcall f (- x x0) (- y y0)))
                   (if (eq what :moved) (apply #'%device 12 r)
                       (progn (setq *grab* nil) (%device 12 0 0 0 0) (when (eq what :released) (funcall done r))))))))

;;; A button has gone down. It can be on a title, on the corner, or inside.
;;;
;;;     x       how far across the display
;;;     y       how far down
;;;     button  :left or :right
(defun %button-pressed (x y button)
  (let* ((w (window-at x y)) (inside (%inside w)) (ix (- x (car inside))) (iy (- y (cadr inside))) (was (eq w (car *windows*))))
    (unless (or was (eq w *desktop*)) (raise-window w))
    (cond ((and (window-framed w) (< iy 0))
           (cond ((eq button :right) (show-menu (%title-menu w)))
                 ((> ix (- (window-width w) 24)) (close-window w))
                 (t (%drag (lambda (dx dy) (list (+ (window-x w) dx) (+ (window-y w) dy) (window-width w) (window-height w)))
                           (lambda (r) (shape-window w (car r) (cadr r)))))))
          ((and (window-framed w) (eq button :left) (> (+ ix 14) (inside-width w)) (> (+ iy 14) (inside-height w)))
           (%drag (lambda (dx dy) (list (window-x w) (window-y w) (max 80 (+ (window-width w) dx)) (max 60 (+ (window-height w) dy))))
                  (lambda (r) (shape-window w (car r) (cadr r) (caddr r) (cadddr r)))))
          (t (when (eq button :left)
               (setq *grab* (lambda (what x y)
                              (let ((ix (- x (car inside))) (iy (- y (cadr inside))))
                                (case what
                                  (:moved (mouse-dragged w ix iy))
                                  (:released (setq *grab* nil) (mouse-released w ix iy)))))))
             (mouse-pressed w ix iy button)))))

;;; What each key gives, from USB code 4 : without Shift, and with it.
(defvar *keyboard* '("abcdefghijklmnopqrstuvwxyz1234567890" "ABCDEFGHIJKLMNOPQRSTUVWXYZ!@#$%^&*()"
                     "-=[]\\#;'`,./" "_+{}|~:\"~<>?"))

;;; The names of the other keys, by their USB codes. (165 isn't a key's : it is Ctrl-F11, for the menu. KEY_MENU, in usb_keycodes.h)
(defvar *key-names* '((40 . #\Newline) (41 . #\Escape) (42 . #\Backspace) (43 . #\Tab) (44 . #\Space) (58 . :f1) (59 . :f2) (60 . :f3)
                      (61 . :f4) (62 . :f5) (63 . :f6) (64 . :f7) (65 . :f8) (66 . :f9) (67 . :f10) (68 . :f11) (69 . :f12)
                      (70 . :print-screen) (71 . :scroll-lock) (72 . :pause) (73 . :insert) (74 . :home) (75 . :page-up) (76 . :delete)
                      (77 . :end) (78 . :page-down) (79 . :right) (80 . :left) (81 . :down) (82 . :up)
                      (84 . #\/) (85 . #\*) (86 . #\-) (87 . #\+) (88 . #\Newline) (89 . #\1) (90 . #\2) (91 . #\3) (92 . #\4)
                      (93 . #\5) (94 . #\6) (95 . #\7) (96 . #\8) (97 . #\9) (98 . #\0) (99 . #\.) (165 . :menu)))

;;; What a key gives.
;;;
;;;     code     its USB code
;;;     Returns  a character, or a name, or NIL
(defun %key (code)
  (let ((shift (if (and *caps-lock* (<= code 29)) (not *shift*) *shift*)))
    (cond ((and (>= code 4) (<= code 39)) (char (if shift (cadr *keyboard*) (car *keyboard*)) (- code 4)))
          ((and (>= code 45) (<= code 56)) (char (if shift (cadddr *keyboard*) (caddr *keyboard*)) (- code 45)))
          ((= code 100) (if shift #\| #\\))
          (t (cdr (assoc code *key-names*))))))

;;; A key has gone down, or is being held.
;;;
;;;     code       its USB code
;;;     modifiers  a bit for each of the keys that are held with others
(defun %key-pressed (code modifiers)
  (setq *control* (logtest modifiers #x11)) (setq *shift* (logtest modifiers #x22)) (setq *alt* (logtest modifiers #x44))
  (if (= code 57) (setq *caps-lock* (not *caps-lock*))
      (let ((key (if (>= code 256) (code-char (- code 256)) (%key code)))) ; (control.py types characters, not keys)
        (cond ((null key) nil)
              ((eq key :menu) (show-menu *main-menu* 20 20))
              ((and *alt* (eq key #\Tab)) (when (cdr *windows*) (raise-window (car (last *windows*)))))
              (*windows* (key-typed (car *windows*) key))))))

;;; Do what an event says.
;;;
;;;     type  the device's number for it
;;;     a     the first number that came with it
;;;     b     the second
;;;     c     the third
(defun %handle (type a b c)
  (when (member type '(3 4 5)) (setq *mouse-x* a) (setq *mouse-y* b))
  (case type
    (1 (%key-pressed a b))
    (3 (when *grab* (funcall *grab* :moved a b)))
    (4 (if *grab* (funcall *grab* :pressed a b) (%button-pressed a b (if (= c 1) :left :right))))
    (5 (when *grab* (funcall *grab* :released a b)))
    (6 (wheel-turned (window-at a b) c))))

;;; Do something for a window, and if there is an error, say so, and carry on.
;;;
;;;     f  what to do, with no arguments
(defun %safely (f)
  (handler-case (%noting-errors (funcall f)) (error (c) (setq *grab* nil) (%device 12 0 0 0 0) (notify (report c)))))

;;; The thread that everything here happens in : it takes events until the machine stops, and between them lets the windows show what
;;; has changed.
(defun %window-loop ()
  (let ((v (vector 0 0 0)))
    (%while t
      (let ((type (%service 26 15 v nil)) (n 0))
        (%while (and (> type 0) (< n 20))
          (let ((type type)) (%safely (lambda () (%handle type (%slot v 0) (%slot v 1) (%slot v 2)))))
          (setq n (+ n 1))
          (setq type (if (< n 20) (%service 26 15 v nil) 0)))) ; (One that is taken has to be done)
      (dolist (w *windows*) (%safely (lambda () (window-update w))))
      (%service 13 5 nil nil))))

;;; Something to be read, with a button to close it.
(defstruct (notice-window (:include window)) lines)

;;; Tell the user something, in a window of its own.
;;;
;;;     text  a string, which is folded to fit
(defun notify (text)
  (let ((lines (%fold text 60)))
    (open-window (make-notice-window :title "Notice" :lines lines :x (truncate (- *display-width* 580) 2) :y (truncate *display-height* 3) :width 580
                              :height (+ *title-height* 60 (* 18 (length lines)))))))

;;; Split text into lines, at spaces if it can.
;;;
;;;     text     a string
;;;     width    how many characters a line can have
;;;     Returns  a list of strings
(defun %fold (text width)
  (let ((lines nil))
    (%while (> (length text) width)
      (let ((at width))
        (%while (and (> at 0) (not (eq (char text at) #\Space))) (setq at (- at 1)))
        (when (= at 0) (setq at width))
        (push (subseq text 0 at) lines)
        (setq text (string-left-trim " " (subseq text at)))))
    (nreverse (cons text lines))))

;;; Draw a notice.
;;;
;;;     w  the notice
(defmethod paint ((w notice-window))
  (let ((y 12)) (dolist (l (notice-window-lines w)) (draw-text w 16 y l) (incf y 18)))
  (let ((x (- (truncate (inside-width w) 2) 30)) (y (- (inside-height w) 32)))
    (fill-rectangle w x y 60 24 (%theme :title)) (draw-text w (+ x 20) (+ y 3) "OK" :font :title :colour :white)))

;;; Any click closes a notice.
;;;
;;;     w  the notice
;;;     x  where
;;;     y  and how far down
(defmethod mouse-released ((w notice-window) x y) (when (> y (- (inside-height w) 40)) (close-window w)))

;;; And so do Return and Escape.
;;;
;;;     w    the notice
;;;     key  the key
(defmethod key-typed ((w notice-window) key) (when (member key '(#\Newline #\Escape)) (close-window w)))

;;; Give the display to windows. Those that were open when the world was saved are still there, moved if the display is smaller.
(defun %start-windows ()
  (setq *clipped* nil) (setq *grab* nil)
  (setq *mouse-x* (truncate *display-width* 2)) (setq *mouse-y* (truncate *display-height* 2)) ; where C starts it
  (%device 2 1)
  (setq *desktop* (make-desktop-window :x 0 :y 0 :width *display-width* :height *display-height* :framed nil :paper (%theme :desktop)))
  (setq *windows* (remove-if #'popup-menu-p *windows*))
  (dolist (w *windows*)
    (setf (window-fresh w) t)
    (when (or (>= (window-x w) (- *display-width* 60)) (>= (window-y w) (- *display-height* 60)))
      (setf (window-x w) 40) (setf (window-y w) 40)))
  (%arrange)
  (dolist (w *windows*) (window-restarted w))
  (start-thread #'%window-loop :name "Windows"))

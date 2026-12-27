;;; *******************************************************************************************
;;;
;;;     Name :      graphics.lisp
;;;     Purpose :   Drawing : the display, colours, fonts, and rectangles and what is left of them.
;;;     Date :      27th December 2026
;;;     Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
;;;
;;; *******************************************************************************************
;;;
;;;     The drawing itself is C's (components/blitter), which is reached through %service 26. lispm/devices.c has the same numbers
;;;     for the operations. A rectangle is a list, (x y width height), and a region is a list of them that don't overlap.

;;; Ask the machine to do something.
;;;
;;;     operation  its number
;;;     numbers    whole numbers, as many as it needs
;;;     Returns    a number, or NIL if it can't
(defun %device (operation &rest numbers) (%service 26 operation (apply #'vector numbers) nil))

;;; How wide the display is, in pixels. It is set when the machine starts.
(defvar *display-width* 1280)

;;; How high the display is, in pixels.
(defvar *display-height* 720)

;;; Find out how big the display is.
;;;
;;;     Returns  T, or NIL if there isn't one, as in the tests
(defun %find-display ()
  (let ((v (vector 0 0)))
    (when (%service 26 1 v nil) (setq *display-width* (%slot v 0)) (setq *display-height* (%slot v 1)) t)))

;;; Colours are whole numbers, 24 bits : 8 each of red, green and blue

;;; Make a colour.
;;;
;;;     red    0 to 255
;;;     green  0 to 255
;;;     blue   0 to 255
(defun rgb (red green blue) (logior (ash (logand red 255) 16) (ash (logand green 255) 8) (logand blue 255)))

;;; The colours that have names.
(defvar *colours* '(:black #x000000 :white #xFFFFFF :red #xC02020 :green #x208040 :blue #x2050B0 :yellow #xF0C020 :orange #xE07820
                    :purple #x7040A0 :brown #x805030 :grey #x808080 :light-grey #xD0D0D0 :dark-grey #x404040 :cyan #x20A0B0 :pink #xF0A0B0))

;;; The colour that somebody meant.
;;;
;;;     c        a number, or a name such as :red
;;;     Returns  the number
(defun %colour (c) (cond ((integerp c) (logand c #xFFFFFF)) (t (or (getf *colours* c) (error "there is no such colour" c)))))

;;; Fonts

;;; The fonts, in the order of their numbers in C.
(defvar *fonts* '(:mono :bold :sans :title :big :small))

;;; A font's number.
;;;
;;;     f  its name : :mono, :bold (the same width), :sans, :title (bold), :big, or :small
(defun %font (f) (or (position f *fonts*) (error "there is no such font" f)))

;;; How high a font's lines are, in pixels.
;;;
;;;     font  its name
(defun font-height (font) (let ((v (vector (%font font) 0))) (if (%service 26 13 v nil) (%slot v 0) 18)))

;;; How wide a font's characters are, in pixels, or 0 if each has its own width.
;;;
;;;     font  its name
(defun font-width (font) (let ((v (vector (%font font) 0))) (if (%service 26 13 v nil) (%slot v 1) 9)))

;;; How wide some text would be, in pixels.
;;;
;;;     text  the text
;;;     font  the font's name
(defun text-width (text &optional (font :sans)) (or (%service 26 14 (vector (%font font) 0 (length text)) text) 0))

;;; Regions

;;; What is in both rectangles.
;;;
;;;     a        a rectangle
;;;     b        another
;;;     Returns  a rectangle, or NIL if nothing is
(defun %both (a b)
  (let* ((x (max (car a) (car b))) (y (max (cadr a) (cadr b)))
         (w (- (min (+ (car a) (caddr a)) (+ (car b) (caddr b))) x))
         (h (- (min (+ (cadr a) (cadddr a)) (+ (cadr b) (cadddr b))) y)))
    (if (and (> w 0) (> h 0)) (list x y w h) nil)))

;;; What is left of one rectangle outside another : strips above, below, left and right.
;;;
;;;     a        the rectangle
;;;     b        what is taken away
;;;     Returns  a region
(defun %rectangle-minus (a b)
  (let ((c (%both a b)))
    (if (null c) (list a)
        (let* ((x (car a)) (y (cadr a)) (w (caddr a)) (h (cadddr a)) (cx (car c)) (cy (cadr c)) (cw (caddr c)) (ch (cadddr c)) (r nil))
          (when (> cy y) (push (list x y w (- cy y)) r))
          (when (< (+ cy ch) (+ y h)) (push (list x (+ cy ch) w (- (+ y h) (+ cy ch))) r))
          (when (> cx x) (push (list x cy (- cx x) ch) r))
          (when (< (+ cx cw) (+ x w)) (push (list (+ cx cw) cy (- (+ x w) (+ cx cw)) ch) r))
          r))))

;;; What is left of a region outside another.
;;;
;;;     a  the region
;;;     b  what is taken away
(defun %region-minus (a b)
  (dolist (x b a) (setq a (mapcan (lambda (y) (%rectangle-minus y x)) a))))

;;; The part of a region that is in a rectangle.
;;;
;;;     region  the region
;;;     r       the rectangle
(defun %region-in (region r) (let ((l nil)) (dolist (x region l) (let ((c (%both x r))) (when c (push c l))))))

;;; A region as a vector, which is how the device wants it.
;;;
;;;     region  the region
(defun %region-vector (region) (apply #'vector (mapcan #'copy-list region)))

;;; What is drawn last is cut to the clip, which is a region as a vector. This is the one that the device has.
(defvar *clipped* nil)

;;; Draw something. Setting the clip and drawing are done together, so that threads can't get in each other's way.
;;;
;;;     clip       a region as a vector. Nothing is drawn outside it
;;;     operation  the device's number for it
;;;     numbers    a vector of what it needs
;;;     data       a string, or NIL
;;;     Returns    what the device did
(defun %draw (clip operation numbers data)
  (let ((held (%hold 1)))
    (unless (eq clip *clipped*) (%service 26 3 clip nil) (setq *clipped* clip))
    (prog1 (%service 26 operation numbers data) (%hold held))))

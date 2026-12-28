;;; *******************************************************************************************
;;;
;;;     Name :      settings.lisp
;;;     Purpose :   The settings, and the menu that changes them.
;;;     Date :      28th December 2026
;;;     Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
;;;
;;; *******************************************************************************************
;;;
;;;     They are kept in /lisp-machine/settings, so a new world has them too. main.c reads the display's size from there.

;;; The settings : names and values.
(defvar *settings* nil)

;;; What each setting is, until it is changed.
(defvar *first-settings* '(:volume 70 :keyboard :us :colours :blue :zone "UK" :display "1280x720"))

;;; The time zones, in the order that C has them (network/src/clock.c).
(defvar *zones* '("UTC" "UK" "Central Europe" "Eastern Europe" "Moscow" "India" "China" "Japan" "Sydney" "New Zealand" "Brazil"
                  "US Eastern" "US Central" "US Mountain" "US Pacific"))

;;; The keyboards, as *keyboard* has them, but for the pound sign.
(defvar *keyboards* '((:us "!@#$%^&*()" "-=[]\\#;'`,./" "_+{}|~:\"~<>?" "\\|") (:uk "!\"@$%^&*()" "-=[]##;'`,./" "_+{}~~:@@<>?" "\\|")))

;;; The colours that can be chosen : the desktop, titles, and the titles of the windows that aren't in front.
(defvar *colour-schemes* '((:blue #x35506B #x2F5D8C #xB4BEC8) (:green #x3C5A48 #x2E7050 #xB6C6BC) (:grey #x505358 #x484C54 #xC0C2C6)
                    (:red #x5C4040 #x8C3A3A #xCCBCBC) (:night #x101418 #x283850 #x8A929A)))

;;; The colours that the system started with. The rest of them stay as they are.
(defvar *first-theme* *theme*)

;;; One of the settings.
;;;
;;;     name     :volume, :keyboard, :colours, :zone or :display, or one of your own
;;;     Returns  its value
(defun setting (name) (getf *settings* name (getf *first-settings* name)))

;;; Change a setting, and keep it on the storage. A program can keep things of its own in the same way.
;;;
;;;     name   its name
;;;     value  :volume is 0 to 100, :keyboard is :uk or :us, :colours is :blue, :green, :grey, :red or :night, :zone is one of *zones*, and
;;;            :display is "1280x720" or "1024x768", from the next start
(defun change-setting (name value)
  (%use-setting name value)
  (let ((l nil) (s *settings*))
    (%while s (unless (eq (car s) name) (setq l (cons (car s) (cons (cadr s) l)))) (setq s (cddr s)))
    (setq *settings* (cons name (cons value l))))
  (write-file "/lisp-machine/settings" (format nil "~s~%" *settings*))
  value)

;;; Do what a setting says.
;;;
;;;     name   its name
;;;     value  its value, which has to be possible
(defun %use-setting (name value)
  (case name
    (:volume (set-volume value))
    (:keyboard (%use-keyboard (or (cdr (assoc value *keyboards*)) (error "there is no such keyboard" value)) (eq value :uk)))
    (:colours (%use-colours (or (cdr (assoc value *colour-schemes*)) (error "there are no such colours" value))))
    (:zone (%service 26 33 (vector (or (position value *zones* :test #'equal) (error "there is no such time zone" value))) nil))))

;;; Have the keys give what is printed on them.
;;;
;;;     k      an entry in *keyboards*, without its name
;;;     pound  T if Shift and 3 is a pound sign, and what is below Escape gives a not sign
(defun %use-keyboard (k pound)
  (let ((numbers (copy-seq (car k))) (others (copy-seq (caddr k))))
    (when pound (setf (char numbers 2) (code-char 163)) (setf (char others 8) (code-char 172)))
    (setq *keyboard* (list "abcdefghijklmnopqrstuvwxyz1234567890" (%concatenate "ABCDEFGHIJKLMNOPQRSTUVWXYZ" numbers) (cadr k) others))))

;;; Change the system's colours, and draw everything again.
;;;
;;;     c  an entry in *colour-schemes*, without its name
(defun %use-colours (c)
  (setq *theme* (append (list :desktop (car c) :title (cadr c) :chosen (cadr c) :other-title (caddr c)) *first-theme*))
  (when *desktop*
    (setf (window-paper *desktop*) (car c))
    (dolist (w (cons *desktop* *windows*)) (setf (window-fresh w) t))
    (%arrange)))

;;; Read the settings, and use them. One that is wrong is left as it was.
(defun %start-settings ()
  (setq *settings* (or (ignore-errors (let ((l (read-from-string (read-file "/lisp-machine/settings")))) (if (listp l) l nil))) nil))
  (dolist (name '(:volume :keyboard :colours :zone)) (ignore-errors (%use-setting name (setting name)))))

;;; Show the choices for a setting. The one that it has is marked.
;;;
;;;     name     the setting
;;;     choices  a list of (text . value)
(defun %show-choices (name choices)
  (show-menu (mapcar (lambda (c) (cons (if (equal (cdr c) (setting name)) (%concatenate (car c) "  (now)") (car c))
                                       (lambda () (change-setting name (cdr c))
                                         (case name (:volume (beep)) (:display (notify "The display will be that size when the machine is next started."))))))
                     choices)))

;;; Show the settings, to be changed.
(defun show-settings ()
  (flet ((names (l) (mapcar (lambda (s) (cons (if (symbolp s) (string-downcase (symbol-name s)) s) s)) l)))
    (show-menu (list (cons (format nil "Volume : ~d" (setting :volume)) (lambda () (%show-choices :volume '(("Silent" . 0) ("30" . 30) ("50" . 50) ("70" . 70) ("85" . 85) ("100" . 100)))))
                     (cons (format nil "Keyboard : ~a" (symbol-name (setting :keyboard))) (lambda () (%show-choices :keyboard '(("UK" . :uk) ("US" . :us)))))
                     (cons (format nil "Colours : ~a" (string-downcase (symbol-name (setting :colours)))) (lambda () (%show-choices :colours (names (mapcar #'car *colour-schemes*)))))
                     (cons (format nil "Time zone : ~a" (setting :zone)) (lambda () (%show-choices :zone (names *zones*))))
                     (cons (format nil "Display : ~a" (setting :display)) (lambda () (%show-choices :display (names '("1280x720" "1024x768")))))))))

;;; *******************************************************************************************
;;;
;;;     Name :      music.lisp
;;;     Purpose :   Sound : notes, tunes, waves and recordings.
;;;     Date :      28th December 2026
;;;     Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
;;;
;;; *******************************************************************************************
;;;
;;;     C makes the sound (components/sound/src/synth.c), with 16 voices. Notes are given to it with the time that they start, so they
;;;     are steady whatever Lisp is doing. None of this is Common Lisp's.

;;; The sounds that C has already, in the order of their numbers.
(defvar *built-in-sounds* '(:sine :triangle :sawtooth :square :noise))

;;; A wave or a recording. number is C's for it, and data a string that C makes it from, with bits, channels, rate, start and size as
;;; C wants them.
(defstruct sound name number data bits channels rate start size)

;;; The next number for a sound. C has 8 to 127 for them.
(defvar *next-sound* 8)

;;; Every sound that somebody made, the newest first.
(defvar *sounds* nil)

;;; Give a sound to C. It is done again if C hasn't got it, as after a restart.
;;;
;;;     s  the sound
(defun %send-sound (s)
  (unless (%service 26 23 (vector (sound-number s) (sound-bits s) (sound-channels s) (sound-rate s) (sound-start s) (sound-size s)) (sound-data s))
    (error "the sound can't be used :" (sound-name s)))
  s)

;;; Make a sound, in place of any with the same name.
;;;
;;;     name      what it is called
;;;     data      a string of bytes
;;;     bits      8, which has no sign, or 16
;;;     channels  1 or 2
;;;     rate      samples a second, or 0 for a wave
;;;     start     where they start in the data
;;;     size      how many bytes there are
(defun %add-sound (name data bits channels rate start size)
  (let* ((old (find name *sounds* :key #'sound-name :test #'equal)) (number (if old (sound-number old) *next-sound*)))
    (when (> number 127) (error "there are too many sounds"))
    (let ((s (%send-sound (make-sound :name name :number number :data data :bits bits :channels channels :rate rate :start start :size size))))
      (if old (setq *sounds* (remove old *sounds*)) (setq *next-sound* (+ number 1)))
      (push s *sounds*)
      s)))

;;; Make a wave, which goes round once for each turn of a note.
;;;
;;;     name      what to call it, such as :organ
;;;     f         a function of how far round it is, from 0 to 1, that gives its height, from -1 to 1
;;;     Returns   the sound, which play-note takes, as it does the name
(defun make-wave (name f)
  (let ((data (make-string 512)))
    (dotimes (i 256)
      (let ((n (logand (round (* 32767 (max -1.0 (min 1.0 (funcall f (/ i 256.0)))))) 65535)))
        (%set-byte data (* i 2) (logand n 255)) (%set-byte data (+ (* i 2) 1) (ash n -8))))
    (%add-sound name data 16 1 0 0 512)))

;;; A number in a string, its lowest byte first.
;;;
;;;     s      the string
;;;     at     where it is
;;;     bytes  how many
(defun %little-number (s at bytes)
  (let ((n 0)) (dotimes (i bytes n) (setq n (+ n (* (%byte s (+ at i)) (ash 1 (* 8 i))))))))

;;; Read a recording : a WAV file, of 8 or 16 bits, in mono or stereo.
;;;
;;;     file     the file's name
;;;     name     what to call it, if it isn't to be that
;;;     Returns  the sound, for play-sound
(defun load-sound (file &optional (name file))
  (let* ((s (read-file file)) (at 12) (format nil) (data nil) (n (length s)))
    (unless (and (> n 44) (string= (subseq s 0 4) "RIFF") (string= (subseq s 8 12) "WAVE")) (error "that isn't a WAV file :" file))
    (%while (and (null data) (<= (+ at 8) n))
      (let ((kind (subseq s at (+ at 4))) (size (%little-number s (+ at 4) 4)))
        (cond ((string= kind "fmt ") (setq format (+ at 8))) ((string= kind "data") (setq data (+ at 8))))
        (if data (setq at size) (setq at (+ at 8 size (mod size 2))))))
    (unless (and format data (eql (%little-number s format 2) 1)) (error "that kind of WAV file can't be played :" file))
    (%add-sound name s (%little-number s (+ format 14) 2) (%little-number s (+ format 2) 2) (%little-number s (+ format 4) 4) data (min at (- n data)))))

;;; The number of a sound.
;;;
;;;     x        a sound, or the name of one
;;;     Returns  its number. Then the sound, or NIL if it is one of C's
(defun %sound-of (x)
  (let ((n (position x *built-in-sounds*)))
    (if n (values n nil)
        (let ((s (if (sound-p x) x (find x *sounds* :key #'sound-name :test #'equal))))
          (unless s (error "there is no such sound" x))
          (values (sound-number s) s)))))

;;; Pitches

;;; How many half tones above C each letter is, from A.
(defvar *letters* '(9 11 0 2 4 5 7))

;;; The number of a pitch, which is how many half tones it is above the lowest C. 60 is the middle one.
;;;
;;;     x        a number, or a name : a letter, then perhaps # for sharp or b for flat, then the octave. c4 is the middle C, and a4 440Hz
;;;     Returns  the number
(defun pitch (x)
  (if (numberp x) x
      (let* ((s (string-downcase (if (symbolp x) (symbol-name x) x))) (n (length s)) (letter (if (> n 1) (- (char-code (char s 0)) 97) -1))
             (octave (if (> n 1) (- (char-code (char s (- n 1))) 48) -1)) (change (if (= n 3) (case (char s 1) (#\# 1) (#\b -1) (t nil)) (if (= n 2) 0 nil))))
        (if (and (<= 0 letter 6) (<= 0 octave 9) change) (+ (nth letter *letters*) change (* 12 (+ octave 1))) (error "that isn't a pitch :" x)))))

;;; How fast a pitch is.
;;;
;;;     x        as for pitch
;;;     Returns  hertz
(defun frequency (x) (* 440.0 (exp (* (- (pitch x) 69) 0.057762265))))

;;; Playing

;;; Hundredths of something, or thousandths, as a whole number.
;;;
;;;     x   a number
;;;     by  100 or 1000
(defun %times (x by) (max 0 (round (* x by))))

;;; Seconds since the sound was started. It is what notes start by.
(defun sound-time () (let ((v (vector 0 0 0))) (%service 26 25 v nil) (/ (%slot v 0) 1000.0)))

;;; Give C a note. If too many are waiting, this waits as well.
;;;
;;;     v  its numbers
;;;     s  the sound, if it is one that somebody made
(defun %give-note (v s)
  (let ((r nil))
    (%while (not (eql r 0))
      (setq r (%service 26 22 v nil))
      (cond ((null r) (setq r 0)) ((= r 1) (sleep 0.05)) ((= r 2) (if s (%send-sound s) (setq r 0)))))))

;;; Play a note. It returns at once, and the note goes on. 16 can be heard together.
;;;
;;;     pitch      its number, 60 for the middle C, or a name such as c4, f#3 or bb5
;;;     seconds    how long until it is let go
;;;     sound      :sine, :triangle, :sawtooth, :square, :noise, or one from make-wave
;;;     volume     0 to 1
;;;     pan        -1 for the left, 0 for the middle, 1 for the right. The board has only the middle
;;;     at         when, by sound-time. If it isn't given it is now
;;;     attack     seconds to get to its loudest
;;;     decay      seconds from there to where it is held
;;;     sustain    how loud that is, 0 to 1
;;;     release    seconds to go once it is let go
;;;     cutoff     what is above this many hertz is made quieter, if it is given
;;;     slide      the pitch that it slides to, if it is given
;;;     hertz      how fast, in place of the pitch
(defun play-note (pitch &optional (seconds 0.25) &key (sound :triangle) (volume 0.7) (pan 0) at (attack 0.005) (decay 0.1) (sustain 0.7) (release 0.1) cutoff slide hertz)
  (multiple-value-bind (number s) (%sound-of sound)
    (%give-note (vector (if at (%times at 1000) 0) number (%times (or hertz (frequency pitch)) 100) (max 1 (%times seconds 1000)) (min 255 (%times volume 255))
                        (max 0 (min 255 (round (+ 128 (* pan 128))))) (%times attack 1000) (%times decay 1000) (min 255 (%times sustain 255)) (%times release 1000)
                        (if cutoff (%times cutoff 1) 0) (if slide (%times (frequency slide) 100) 0))
                s)
    nil))

;;; Play a recording.
;;;
;;;     sound   from load-sound, or its name
;;;     speed   1 is as it was recorded, and 2 is twice as fast, and higher
;;;     volume  0 to 1
;;;     pan     -1 to 1, as for play-note
;;;     at      when, by sound-time, if it isn't to be now
(defun play-sound (sound &key (speed 1) (volume 1) (pan 0) at)
  (multiple-value-bind (number s) (%sound-of sound)
    (%give-note (vector (if at (%times at 1000) 0) number (%times speed 100) 0 (min 255 (%times volume 255)) (max 0 (min 255 (round (+ 128 (* pan 128))))) 0 0 255 5 0 0) s)
    nil))

;;; Play a tune. It returns once the last note has been given, which is usually at once, and the tune goes on.
;;;
;;;     notes     a list. Each is a pitch, which lasts one beat, or (pitch beats). NIL for a pitch is a rest, and a list of pitches is a chord
;;;     tempo     beats a minute
;;;     at        when, by sound-time, if it isn't to be now
;;;     options   anything else that play-note takes, such as :sound
;;;     Returns   when it ends, by sound-time, to start another part of it by
(defun play-tune (notes &rest options)
  (let* ((beat (/ 60.0 (or (cadr (member :tempo options)) 120))) (time (or (cadr (member :at options)) (+ (sound-time) 0.05))) (others nil))
    (%while options
      (unless (member (car options) '(:tempo :at)) (setq others (cons (car options) (cons (cadr options) others))))
      (setq options (cddr options)))
    (dolist (x notes time)
      (let* ((what (if (consp x) (car x) x)) (seconds (* beat (if (and (consp x) (cdr x)) (cadr x) 1))))
        (dolist (p (if (listp what) what (list what)))
          (apply #'play-note p (* seconds 0.9) :at time others))
        (setq time (+ time seconds))))))

;;; Make a short sound, to be noticed.
;;;
;;;     hertz    how high
;;;     seconds  how long
(defun beep (&optional (hertz 880) (seconds 0.1)) (play-note 0 seconds :hertz hertz :sound :sine))

;;; Stop everything that is playing, and what is still to come.
(defun silence () (%service 26 24 nil nil) nil)

;;; How loud everything is.
;;;
;;;     n  0 to 100
(defun set-volume (n) (%service 26 26 (vector (max 0 (min 100 n))) nil) n)

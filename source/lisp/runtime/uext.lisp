;;; *******************************************************************************************
;;;
;;;     Name :      uext.lisp
;;;     Purpose :   The board's UEXT connector : serial, I2C, SPI and pins.
;;;     Date :      28th December 2026
;;;     Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
;;;
;;; *******************************************************************************************
;;;
;;;     components/uext is the C. None of this is Common Lisp's. Each part has its pins from when it is first used until a restart.

;;; What went wrong, by the number that C gives.
;;;
;;;     r        the number, or NIL
;;;     Returns  r, if it is 0 or 1
(defun %uext-result (r)
  (case r
    ((0 1) r)
    (2 (error "those pins are being used for something else"))
    (3 (error "only the board has a UEXT connector"))
    (t (error "UEXT can't do that"))))

;;; Use the serial port : pin 3 sends, and pin 4 receives. What is printed is sent at the end of each line, or by finish-output, and
;;; read-line waits for a line. On the PC it is TCP port 6511, if it was started with -uart.
;;;
;;;     baud     bits a second
;;;     bits     in each byte, 5 to 8
;;;     parity   :none, :odd or :even
;;;     Returns  a stream
(defun open-serial (&optional (baud 115200) &key (bits 8) (parity :none))
  (%uext-result (%service 26 27 (vector baud bits (or (position parity '(:none :odd :even)) (error "that isn't a parity :" parity))) nil))
  (%line-stream "Serial" #'serial-send (lambda () (let ((s (serial-receive))) (values (length s) s))) (lambda () nil)))

;;; Send bytes on the serial port, exactly as they are. open-serial has to have been used first.
;;;
;;;     s  a string
(defun serial-send (s)
  (let ((at 0) (n (length s)))
    (%while (< at n)
      (let ((sent (%service 26 28 (vector at) s))) (if (eql sent 0) (sleep 0.01) (setq at (+ at (or sent n))))))
    nil))

;;; What has come from the serial port. It doesn't wait.
;;;
;;;     Returns  a string, which is empty if nothing has
(defun serial-receive ()
  (let ((s (make-string 1024))) (%part s 0 (or (%service 26 29 nil s) 0))))

;;; Bytes for C to send, and room for those that come back.
;;;
;;;     bytes    a list or vector of numbers, or a string
;;;     size     how long it has to be at least
;;;     Returns  the string, and how many bytes there were
(defun %bytes-to-send (bytes size)
  (let* ((n (length bytes)) (s (make-string (max n size 1))))
    (if (stringp bytes) (dotimes (i n) (%set-byte s i (%byte bytes i)))
        (let ((i 0)) (map nil (lambda (b) (%set-byte s i (logand b 255)) (setq i (+ i 1))) bytes)))
    (values s n)))

;;; The bytes that came back.
;;;
;;;     s  the string that they are in
;;;     n  how many
(defun %bytes-back (s n) (let ((l nil)) (dotimes (i n (nreverse l)) (push (%byte s i) l))))

;;; Write to something on the I2C bus, or read from it, or write and then read. Pin 5 is the clock and pin 6 the data. It runs at 100kHz.
;;;
;;;     address  the thing's, 0 to 127
;;;     bytes    what to write : a list of numbers, or a string
;;;     count    how many bytes to read then
;;;     Returns  a list of what was read, or T if nothing was to be. NIL if nothing answered
(defun i2c (address bytes &optional (count 0))
  (multiple-value-bind (s n) (%bytes-to-send bytes count)
    (if (eql (%uext-result (%service 26 30 (vector address n count) s)) 1) (if (> count 0) (%bytes-back s count) t) nil)))

;;; Look for what is on the I2C bus.
;;;
;;;     Returns  a list of the addresses that answer
(defun i2c-devices () (let ((l nil)) (dotimes (i 112 (nreverse l)) (when (and (> i 7) (i2c i nil)) (push i l)))))

;;; Send bytes by SPI, and get as many back. Pin 7 is in, 8 out, 9 the clock and 10 the select, which is low while it happens.
;;;
;;;     bytes    a list of numbers, or a string. 4096 at the most
;;;     hertz    how fast, 10000 to 40000000
;;;     mode     0 to 3
;;;     Returns  a list of what came back
(defun spi (bytes &key (hertz 1000000) (mode 0))
  (multiple-value-bind (s n) (%bytes-to-send bytes 0)
    (%uext-result (%service 26 31 (vector hertz mode n) s))
    (%bytes-back s n)))

;;; Read one of the connector's pins, that isn't being used for anything else.
;;;
;;;     pin       3 to 10
;;;     pull-up   T if it is to be 1 when nothing is connected
;;;     Returns   0 or 1
(defun read-pin (pin &optional pull-up)
  (let ((v (vector pin (if pull-up 1 0)))) (%uext-result (%service 26 32 v nil)) (%slot v 1)))

;;; Set one of the connector's pins, which is at 3.3V for 1, and must never have more than that put on it.
;;;
;;;     pin    3 to 10
;;;     level  0 or 1
(defun write-pin (pin level)
  (%uext-result (%service 26 32 (vector pin (if (eql level 0) 2 3)) nil)) level)

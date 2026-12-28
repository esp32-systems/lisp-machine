;;; *******************************************************************************************
;;;
;;;     Name :      internet.lisp
;;;     Purpose :   Pages, connections, and the time.
;;;     Date :      28th December 2026
;;;     Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
;;;
;;; *******************************************************************************************
;;;
;;;     C does the work (components/network) in a thread of its own. Here it is asked, and only the thread that asked waits, so the
;;;     windows and everything else carry on.

;;; Something went wrong with the network.
(defstruct (network-error (:include error)))

;;; What C's numbers for what went wrong mean.
;;;
;;;     n  the number
(defun %network-problem (n)
  (case n (-1 "it can't be found") (-2 "there are too many connections open") (-3 "that isn't an address") (-4 "the other end has closed it")
        (t "it can't be reached, or there was no answer")))

;;; Ask the network to do something, and wait until it has.
;;;
;;;     action      0 to open, 1 to read, 2 to write, or 3 to close
;;;     connection  its number, but for opening
;;;     data        the address, or what to write, or NIL
;;;     size        the most to read
;;;     Returns     the result, a number, which is less than 0 if it went wrong. Then what was read, if anything was
(defun %ask-network (action connection data size)
  (let ((n (%service 26 18 (vector action connection size) data)) (v (vector 0 0)) (text nil))
    (unless n (error (make-network-error :message "the network can't be asked for any more")))
    (unwind-protect
        (progn
          (%set-slot v 0 n)
          (%while (eql (%service 26 19 v nil) 0) (sleep 0.005))
          (when (and (= action 1) (> (%slot v 1) 0)) (setq text (make-string (%slot v 1)))))
      (%service 26 20 (vector n) text))
    (values (%slot v 1) text)))

;;; Open an address.
;;;
;;;     address  http://, https:// or tcp://
;;;     Returns  the connection's number
(defun %open-connection (address)
  (let ((n (%ask-network 0 0 address 0)))
    (when (< n 0) (error (make-network-error :message (%concatenate (%network-problem n) " :") :things (list address))))
    n))

;;; Get a page, or any other file, from the internet. The certificates of https are checked. Ours, not Common Lisp's.
;;;
;;;     address  starting with http:// or https://
;;;     Returns  what is there, as a string
(defun fetch (address)
  (let ((c (%open-connection address)) (parts nil) (more t))
    (unwind-protect
        (%while more
          (multiple-value-bind (n text) (%ask-network 1 c nil 8192)
            (cond ((> n 0) (push text parts)) ((= n 0) (setq more nil))
                  (t (error (make-network-error :message (%concatenate (%network-problem n) " :") :things (list address)))))))
      (%ask-network 3 c nil 0))
    (%join-parts (nreverse parts))))

;;; Put strings together, however many there are.
;;;
;;;     parts  a list of them
(defun %join-parts (parts)
  (let ((n 0) (at 0))
    (dolist (p parts) (setq n (+ n (%size p))))
    (let ((s (make-string n)))
      (dolist (p parts s) (dotimes (i (%size p)) (%set-byte s at (%byte p i)) (setq at (+ at 1)))))))

;;; Get a file from the internet, and keep it.
;;;
;;;     address  starting with http:// or https://
;;;     name     the file to write
;;;     Returns  how many bytes there were
(defun fetch-file (address name) (let ((text (fetch address))) (write-file name text) (length text)))

;;; Make a stream for something that sends and receives. What is printed to it goes at the end of each line, or by finish-output, and
;;; reading waits for a line. The return that many end their lines with is taken off.
;;;
;;;     name      what to call it
;;;     give      a function that sends a string
;;;     take      a function that gives how many bytes have come and a string of them. It gives 0 if there are none yet, and less at the end
;;;     finished  a function that closes it
(defun %line-stream (name give take finished)
  (let ((out (make-string-output-stream)) (coming "") (at 0) (ended nil))
    (labels ((send () (let ((text (get-output-stream-string out))) (when (> (length text) 0) (funcall give text))))
             (cut (end) (let ((l (%part coming at end)) (n (- end at)))
                          (setq at (min (%size coming) (+ end 1)))
                          (if (and (> n 0) (eq (%byte l (- n 1)) 13)) (%part l 0 (- n 1)) l)))
             (line ()
               (send)
               (let ((found nil) (over nil) (from at))
                 (%while (not (or found over))
                   (let ((i from) (n (%size coming)))
                     (%while (and (< i n) (not (eq (%byte coming i) 10))) (setq i (+ i 1)))
                     (cond ((< i n) (setq found (cut i)))
                           (ended (if (< at n) (setq found (cut n)) (setq over t)))
                           (t (multiple-value-bind (got text) (funcall take)
                                (setq from (- n at))
                                (cond ((> got 0) (setq coming (%concatenate (%part coming at n) text)) (setq at 0))
                                      ((= got 0) (setq coming (%part coming at n)) (setq at 0) (sleep 0.02))
                                      (t (setq from at) (setq ended t))))))))
                 found)))
      (make-stream :name name :direction :io :reader #'line
                   :writer (lambda (n) (%stream-put out n) (when (eq n 10) (send)))
                   :manager (lambda (what) (if (eq what :finish) (send) (funcall finished)))))))

;;; Connect to another computer. What is printed to the stream is sent at the end of each line, or by finish-output, and reading waits
;;; for a line. The return that many end their lines with is taken off. Ours, not Common Lisp's.
;;;
;;;     host     its name, or its address
;;;     port     a number
;;;     Returns  a stream, to close when it is finished with
(defun open-connection (host port)
  (let ((c (%open-connection (format nil "tcp://~a:~d" host port))))
    (%line-stream (format nil "~a:~d" host port)
                  (lambda (text) (let ((n (%ask-network 2 c text 0)))
                                   (when (< n 0) (error (make-network-error :message (%concatenate (%network-problem n) " :") :things (list host))))))
                  (lambda () (%ask-network 1 c nil 4096))
                  (lambda () (%ask-network 3 c nil 0)))))

;;; Is there a network ?
;;;
;;;     Returns  :ready, :off, :broken, :no-cable, or :no-address if it is still waiting for one. Then this machine's address
(defun network-state ()
  (let* ((text (make-string 40)) (n (%service 26 17 nil text)))
    (values (if n (nth n '(:off :broken :no-cable :no-address :ready)) :broken) (string-right-trim " " text))))

;;; The time

;;; The clock.
;;;
;;;     Returns  days since 1970, seconds since midnight, and how many seconds ahead of Greenwich that is
(defun %clock () (let ((v (vector 0 0 0))) (%service 26 21 v nil) (values (%slot v 0) (%slot v 1) (%slot v 2))))

;;; The time, as a number of seconds since the start of 1900. The board gets the time from the internet.
(defun get-universal-time () (multiple-value-bind (days seconds ahead) (%clock) (+ (* (+ days 25567) 86400) (- seconds ahead))))

;;; A day's date.
;;;
;;;     days     since the start of 1970
;;;     Returns  the day of the month, the month from 1, and the year
(defun %date-of (days)
  (let* ((z (+ days 719468)) (era (floor z 146097)) (of-era (- z (* era 146097)))
         (year (floor (- of-era (floor of-era 1460) (- (floor of-era 36524)) (floor of-era 146096)) 365))
         (of-year (- of-era (- (+ (* 365 year) (floor year 4)) (floor year 100)))) (m (floor (+ (* 5 of-year) 2) 153)) (month (if (< m 10) (+ m 3) (- m 9))))
    (values (+ (- of-year (floor (+ (* 153 m) 2) 5)) 1) month (+ year (* era 400) (if (<= month 2) 1 0)))))

;;; The date and time here. Common Lisp's gives nine values, and there are only four here, so these are lists.
;;;
;;;     Returns  a list of the year, month and day, one of the hour, minute and second, and the day of the week, from 0 for Monday
(defun date-and-time ()
  (multiple-value-bind (days seconds) (%clock)
    (multiple-value-bind (day month year) (%date-of days)
      (values (list year month day) (list (floor seconds 3600) (floor (mod seconds 3600) 60) (mod seconds 60)) (mod (+ days 3) 7)))))

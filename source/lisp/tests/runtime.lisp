;;; *******************************************************************************************
;;;
;;;     Name :      runtime.lisp
;;;     Purpose :   The main program of a world that runs base.lisp, and tests of what is below that.
;;;     Date :      27th December 2026
;;;     Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
;;;
;;; *******************************************************************************************

(check (list (* 123456789 987654321) (- (* 99999 99999 99999))) (121932631112635269 -999970000299999))
(check (multiple-value-bind (q r) (truncate (* 123456789012345678901234567890 -7) 1000000007000000001) (list q r)) (-864197517037 -37132185444458193))
(check (list (floor (- (ash 1 70)) 3) (mod (- (ash 1 70)) 3)) (-393530540239137101142 2))
(check (list (ash 1 100) (ash (ash 1 100) -99) (ash -12345678901234567890 -33)) (1267650600228229401496703205376 2 -1437226183))
(check (list (logand -1 (ash 1 40)) (logior (ash 1 35) 5) (logxor (ash 1 33) -1) (lognot (ash 1 32))) (1099511627776 34359738373 -8589934593 -4294967297))
(check (list (+ 1073741823 1) (- -1073741824 1) (* 32768 32768) (* -32768 32768) (- 1073741824 1)) (1073741824 -1073741825 1073741824 -1073741824 1073741823))
(check (list (integer-length 255) (integer-length -256) (integer-length (ash 1 64))) (8 8 65))
(check (list (< 5 (ash 1 40)) (> 5 (ash 1 40)) (= (ash 1 40) (ash 2 39)) (eql (ash 1 40) (ash 2 39)) (< 1 2 3) (< 1 3 2)) (t nil t t t nil))
(check (let ((h (make-hash-table)) (keys nil) (wrong 0))
         (dotimes (i 3000) (let ((k (list i))) (push k keys) (setf (gethash k h) i)))
         (dolist (k keys) (unless (eql (gethash k h) (car k)) (incf wrong)))
         (list wrong (hash-table-count h))) (0 3000))
(check (intern "ABC") abc)
(check (list (keywordp :a) (symbol-name :a) (keywordp 'a) (eq (intern ":QWE") :qwe)) (t "A" nil t))
(check (%shown '(a "b\"" #\c 'd (1 . 2) :e -5) t) "(A \"b\\\"\" #\\c 'D (1 . 2) :E -5)")
(check (list (length "abc") (aref "abc" 1) (aref (vector 1 2 3) 2)) (3 #\b 3))
(check (apply #'+ (let ((l nil)) (dotimes (i 300 l) (push i l)))) 44850)
(check (list (+ 0.5 1) (* 1.5 -2)) (1.5 -3.0))

(defun read-text (s) (let ((*text* s) (*at* 0)) (%read)))
(check (list (= (read-text "0.5") 0.5) (= (read-text "-12.25") -12.25) (read-text "1+") (read-text "-") (read-text "...")) (t t 1+ - ...))
(check (read-text "(a . b) c") (a . b))
(check (read-text "#| x #| y |# |# (1 ;c
 #x1F #\\Space \"a\\\"b\" `(a ,b ,@c))") (1 31 #\Space "a\"b" `(a ,b ,@c)))

(defun main ()
  (princ *tests*) (princ " tests in all, ") (princ *failures*) (princ " wrong") (terpri)
  (%exit *failures*))

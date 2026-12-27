;;; *******************************************************************************************
;;;
;;;     Name :      library.lisp
;;;     Purpose :   Tests of runtime/library.lisp, which a running world loads, and so compiles itself.
;;;     Date :      27th December 2026
;;;     Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
;;;
;;; *******************************************************************************************

(defmacro check (form expected)                         ; as printed, so that vectors can be compared
  (let ((v (gensym)))
    `(let ((,v (handler-case ,form (error (c) (report c)))))
       (setq *tests* (+ *tests* 1))
       (unless (equal (%shown ,v t) (%shown ',expected t))
         (setq *failures* (+ *failures* 1))
         (princ "wrong : ") (print ',form) (princ "   gave ") (print ,v)))))

(check (sort '(3 1 2 5 4) #'<) (1 2 3 4 5))
(check (sort (vector "b" "c" "a") #'string<) #("a" "b" "c"))
(check (sort '((1 . a) (0 . b) (1 . c) (0 . d)) #'< :key #'car) ((0 . b) (0 . d) (1 . a) (1 . c)))
(check (loop for i from 1 to 5 collect (* i i)) (1 4 9 16 25))
(check (loop for x in '(1 2 3 4) when (evenp x) collect x) (2 4))
(check (loop for (a b) in '((1 2) (3 4)) for i from 0 collect (list i b a)) ((0 2 1) (1 4 3)))
(check (loop for x across "abc" for y on '(1 2 3) collect (cons x y)) ((#\a 1 2 3) (#\b 2 3) (#\c 3)))
(check (loop for i downfrom 10 to 4 by 3 collect i) (10 7 4))
(check (loop for x = 1 then (* x 2) while (< x 50) sum x) 63)
(check (loop repeat 3 for i from 5 maximize i) 7)
(check (loop for x in '(1 3 5) always (oddp x)) t)
(check (loop with n = 0 for x in '(1 2) do (setq n (+ n x)) finally (return (list n 'done))) (3 done))
(check (let ((h (make-hash-table))) (setf (gethash 1 h) 2) (setf (gethash 3 h) 4) (remhash 1 h) (list (loop for k being the hash-keys of h collect k) (hash-table-count h) (gethash 1 h))) ((3) 1 nil))
(check (format nil "~a ~s ~5d|~5,'0d|~x ~~ ~c" "a" "b" 42 -7 255 #\z) "a \"b\"    42|000-7|FF ~ z")
(check (format nil "~{~a~^, ~}; ~[zero~;one~;two~] ~:[no~;yes~] ~:p" '(1 2 3) 1 t) "1, 2, 3; one yes s")
(check (format nil "~8a|~8@a|~,3f|~6,1f" 'left 'right 3.14159 2.25) "LEFT    |   RIGHT|3.142|   2.3")
(check (list (find 3 '(1 2 3)) (position #\c "abc") (count 1 #(1 2 1)) (remove 1 '(1 2 1)) (find-if #'evenp '(1 4))) (3 2 2 (2) 4))
(check (reduce #'+ '(1 2 3) :initial-value 10) 16)
(check (reduce #'list '(1 2 3) :from-end t) (1 (2 3)))
(check (list (subseq "hello" 1 3) (subseq '(1 2 3 4) 1 3) (subseq #(1 2 3) 1) (concatenate 'string "ab" "cd")) ("el" (2 3) #(2 3) "abcd"))
(check (list (expt 2 100) (isqrt 1000000000000000000000) (gcd 12 18) (lcm 4 6)) (1267650600228229401496703205376 31622776601 6 12))
(check (list (some #'evenp '(1 2)) (every #'evenp '(2 4)) (every #'< '(1 2) '(2 3)) (notany #'oddp '(1))) (t t t nil))
(check (list (string-downcase "ABC") (string-trim " " "  x ") (search "lo" "hello") (parse-integer " 42 ")) ("abc" "x" 3 42))
(check (let ((n 0) (v (vector 1 2 3))) (incf (aref v (progn (setq n (+ n 1)) 1)) 5) (push 0 (aref v 2)) (list n v)) (1 #(1 7 (0 . 3))))
(check (do ((i 0 (+ i 1)) (l nil (cons i l))) ((= i 3) l)) (2 1 0))
(check (multiple-value-list (ceiling 7 2)) (4 -1))
(check (typecase 5 (string 'no) (integer 'yes)) yes)
(check (list (union '(1 2) '(2 3)) (intersection '(1 2) '(2 3)) (set-difference '(1 2) '(2 3)) (remove-duplicates '(1 2 1))) ((1 2 3) (2) (1) (2 1)))
(check (list (nconc (list 1 2) nil (list 3)) (butlast '(1 2 3)) (getf '(:a 1 :b 2) :b) (subst 9 1 '(1 (1 2)))) ((1 2 3) (1 2) 2 (9 (9 2))))
(check (let ((l nil)) (dotimes (i 500 (length (remove-duplicates (sort l #'<)))) (push (random 50) l))) 50)

;;; *******************************************************************************************
;;;
;;;     Name :      self.lisp
;;;     Purpose :   The main program of a world that compiles its own source, which must come out the same.
;;;     Date :      27th December 2026
;;;     Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
;;;
;;; *******************************************************************************************

(defun main ()
  (print (make-world *own-files* "../../build/test/second.world"))
  (%exit 0))

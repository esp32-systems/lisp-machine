;;; *******************************************************************************************
;;;
;;;     Name :      system.lisp
;;;     Purpose :   The desktop's menu.
;;;     Date :      27th December 2026
;;;     Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
;;;
;;; *******************************************************************************************

(add-to-menu "Listener" #'open-listener)
(add-to-menu "Editor" (lambda () (edit)))
(add-to-menu "Files" (lambda () (show-files)))
(add-to-menu "Where it went wrong" #'show-error)
(add-to-menu "Settings" #'show-settings)
(add-to-menu "Save the world" (lambda () (%run-for-window #'save-world "Save the world")))

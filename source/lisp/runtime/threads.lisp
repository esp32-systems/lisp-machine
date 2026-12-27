;;; *******************************************************************************************
;;;
;;;     Name :      threads.lisp
;;;     Purpose :   Threads : several things going on at once.
;;;     Date :      27th December 2026
;;;     Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
;;;
;;; *******************************************************************************************
;;;
;;;     They take turns of about 10ms on one processor. The kernel changes them, when a function starts or a loop goes round.
;;;     Each has its own bindings of special variables, and starts with their values outside every binding.

;;; A thread. id is the kernel's number, or NIL when it has ended. result is what its function returned, and problem the condition
;;; that ended it, if one did.
(defstruct thread name id result problem)

;;; Every thread that hasn't ended, the newest first. The first is made when it is wanted.
(defvar *threads* nil)

;;; Keep other threads from running while the body does. It should be short.
;;;
;;;     body  what to do
(defmacro without-interrupts (&rest body)
  (let ((held (gensym))) `(let ((,held (%hold 1))) (unwind-protect (progn ,@body) (%hold ,held)))))

;;; The thread that is running.
(defun current-thread ()
  (let ((id (%service 15 nil nil nil)))
    (or (dolist (x *threads* nil) (when (eql (thread-id x) id) (return x)))
        (let ((x (make-thread :name "Listener" :id id))) (without-interrupts (setq *threads* (append *threads* (list x)))) x))))

;;; Every thread that hasn't ended, in a new list.
(defun all-threads () (current-thread) (copy-list *threads*))

;;; Has a thread not ended ?
;;;
;;;     x  the thread
(defun thread-alive-p (x) (if (thread-id x) t nil))

;;; Take a thread off the list.
;;;
;;;     x  the thread
(defun %forget-thread (x) (without-interrupts (setq *threads* (remove x *threads*)) (%set-slot x 2 nil)))

;;; Start a function in a thread of its own. An error in it is reported, and ends only that thread.
;;;
;;;     f        a function with no arguments
;;;     name     for people to see
;;;     Returns  the thread
(defun start-thread (f &key (name "Thread"))
  (let ((x (make-thread :name name)))
    (current-thread)
    (without-interrupts
      (let ((id (%service 12
                          (lambda ()
                            (handler-case (%noting-errors (catch '%stop (%set-slot x 3 (funcall f))))
                              (error (c) (%set-slot x 4 c) (format t "~%Error in the thread ~a : ~a~%" name (report c))))
                            (let ((id (thread-id x))) (%forget-thread x) (%service 14 id nil nil)))
                          nil nil)))
        (when (< id 0) (error "there are too many threads"))
        (%set-slot x 2 id)
        (push x *threads*)))
    x))

;;; End a thread. Its unwind-protects aren't run.
;;;
;;;     x  the thread
(defun destroy-thread (x)
  (let ((id (thread-id x)))
    (when (eql id 0) (error "the listener can't be ended"))
    (when id (%forget-thread x) (%service 14 id nil nil))
    x))

;;; Stop what a thread is doing. A listener's goes back to its prompt, and any other ends. Its unwind-protects are run.
;;;
;;;     x  the thread, which can't be this one
(defun stop-thread (x) (when (thread-id x) (%service 27 (thread-id x) (lambda () (throw '%stop nil)) nil)) x)

;;; Let the other threads have a turn.
(defun thread-yield () (%service 13 0 nil nil))

;;; Wait.
;;;
;;;     seconds  how long, which can have a point
(defun sleep (seconds)
  (%service 13 (if (integerp seconds) (* seconds 1000) (max 0 (%float-integer (+ (* seconds 1000) 0.5)))) nil nil))

;;; Milliseconds since some time. They start again after six days.
(defun milliseconds () (%service 16 nil nil nil))

;;; Wait until something is true.
;;;
;;;     f  a function with no arguments, which is asked every few milliseconds
(defun wait-until (f) (%while (not (funcall f)) (%service 13 5 nil nil)))

;;; Wait for a thread to end.
;;;
;;;     x        the thread
;;;     Returns  what its function returned
(defun join-thread (x) (wait-until (lambda () (null (thread-id x)))) (thread-result x))

;;; Something that only one thread can have at a time.
(defstruct lock name owner)

;;; Wait for a lock, and take it.
;;;
;;;     x  the lock
(defun acquire-lock (x)
  (let ((me (current-thread)) (done nil))
    (when (eq (lock-owner x) me) (error "this thread has the lock ~a already" (lock-name x)))
    (%while (not done)
      (without-interrupts (unless (lock-owner x) (%set-slot x 2 me) (setq done t)))
      (unless done (thread-yield)))
    x))

;;; Give a lock up.
;;;
;;;     x  the lock
(defun release-lock (x) (%set-slot x 2 nil) x)

;;; Do something while no other thread has a lock.
;;;
;;;     lock  the lock
;;;     body  what to do
(defmacro with-lock (lock &rest body)
  (let ((g (gensym))) `(let ((,g (acquire-lock ,lock))) (unwind-protect (progn ,@body) (release-lock ,g)))))

;;; Say how long something takes.
;;;
;;;     form     what to do
;;;     Returns  its value
(defmacro time (form)
  (let ((start (gensym))) `(let ((,start (milliseconds))) (multiple-value-prog1 ,form (format t "~d ms~%" (- (milliseconds) ,start))))))

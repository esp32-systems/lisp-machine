;;; *******************************************************************************************
;;;
;;;     Name :      assembler.lisp
;;;     Purpose :   RISC-V instructions to bytes, using the 16 bit ones wherever they will do.
;;;     Date :      27th December 2026
;;;     Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
;;;
;;; *******************************************************************************************
;;;
;;;     An instruction is a list, in the usual order : (add a0 a1 a2), (addi a0 a0 4), (lw a0 4 sp),
;;;     (sw a0 4 sp), (beq a0 a1 label), (j label), (jal ra label), (jalr ra 0 t1), (li a0 1234),
;;;     (lui a0 imm20). A symbol by itself is a label. A label belongs to one function, and calls
;;;     between functions go through symbols, so nothing else has to be put right afterwards.
;;;

(let ((n 0))
  (dolist (r '(zero ra sp gp tp t0 t1 t2 s0 s1 a0 a1 a2 a3 a4 a5 a6 a7 s2 s3 s4 s5 s6 s7 s8 s9 s10 s11 t3 t4 t5 t6))
    (setf (get r 'register) n) (incf n))
  (setq n 0)
  (dolist (r '(ft0 ft1 ft2 ft3 ft4 ft5 ft6 ft7 fs0 fs1 fa0 fa1 fa2 fa3 fa4 fa5))
    (setf (get r 'register) n) (incf n)))

(defmacro define-instructions (kind &rest rows)
  `(dolist (row ',rows)
     (setf (get (car row) 'kind) ',kind)
     (setf (get (car row) 'codes) (cdr row))))

;; name, funct3, funct7
(define-instructions r
  (add 0 0) (sub 0 32) (sll 1 0) (slt 2 0) (sltu 3 0) (xor 4 0) (srl 5 0) (sra 5 32) (or 6 0) (and 7 0)
  (mul 0 1) (mulh 1 1) (mulhsu 2 1) (mulhu 3 1) (div 4 1) (divu 5 1) (rem 6 1) (remu 7 1))
(define-instructions i (addi 0) (slti 2) (sltiu 3) (xori 4) (ori 6) (andi 7))
(define-instructions shift (slli 1 0) (srli 5 0) (srai 5 32))
;; name, funct3, major opcode
(define-instructions load (lb 0 3) (lh 1 3) (lw 2 3) (lbu 4 3) (lhu 5 3) (flw 2 7))
(define-instructions store (sb 0 35) (sh 1 35) (sw 2 35) (fsw 2 39))
(define-instructions branch (beq 0 bne) (bne 1 beq) (blt 4 bge) (bge 5 blt) (bltu 6 bgeu) (bgeu 7 bltu))
;; name, funct7, then funct3 (7 is the usual rounding), and rs2 if it is fixed
(define-instructions f
  (fadd.s 0 7) (fsub.s 4 7) (fmul.s 8 7) (fdiv.s 12 7) (fsqrt.s 44 7 0) (feq.s 80 2) (flt.s 80 1) (fle.s 80 0)
  (fcvt.w.s 96 1 0) (fcvt.s.w 104 7 0) (fmv.x.w 112 0 0) (fmv.w.x 120 0 0))

(defun %register (r)
  (or (get r 'register) (error "no such register" r)))

(defun fits (n bits)                                    ; as a signed number
  (let ((top (ash 1 (- bits 1)))) (and (>= n (- top)) (< n top))))

(defun %field (n from count to)                         ; count bits of n, starting at from, moved to to
  (ash (logand (ash n (- from)) (- (ash 1 count) 1)) to))

(defun %small (r) (and (>= r 8) (< r 16)))              ; a register that most 16 bit instructions can use

(defun %word (n)                                        ; the bottom 32 bits, as a signed number
  (let ((n (logand n #xFFFFFFFF))) (if (< n #x80000000) n (- n #x100000000))))

;;; The 16 bit instructions. Each gives nil if it won't do.

(defun %ci (f3 op rd imm)
  (logior (ash f3 13) (%field imm 5 1 12) (ash rd 7) (%field imm 0 5 2) op))

(defun %short-addi (rd rs imm)
  (cond ((and (= rd 0) (= rs 0) (= imm 0)) 1)
        ((= rd 0) nil)
        ((and (= rs 2) (%small rd) (> imm 0) (< imm 1024) (= (logand imm 3) 0))
         (logior (%field imm 4 2 11) (%field imm 6 4 7) (%field imm 2 1 6) (%field imm 3 1 5) (ash (- rd 8) 2)))
        ((and (= rd rs) (/= imm 0) (fits imm 6)) (%ci 0 1 rd imm))
        ((and (= rd 2) (= rs 2) (/= imm 0) (fits imm 10) (= (logand imm 15) 0))
         (logior #x6101 (%field imm 9 1 12) (%field imm 4 1 6) (%field imm 6 1 5) (%field imm 7 2 3) (%field imm 5 1 2)))
        ((and (= rs 0) (fits imm 6)) (%ci 2 1 rd imm))
        ((and (= imm 0) (/= rs 0)) (logior #x8002 (ash rd 7) (ash rs 2)))))

(defun %short-r (op rd a b)
  (let ((code (case op (sub 0) (xor 1) (or 2) (and 3))))
    (when (and (= rd b) (/= rd a) (not (eq op 'sub))) (setq b a) (setq a rd))
    (cond ((eq op 'add)
           (cond ((or (= rd 0) (= b 0)) (if (and (/= rd 0) (/= a 0)) (logior #x8002 (ash rd 7) (ash a 2)) nil))
                 ((= a 0) (logior #x8002 (ash rd 7) (ash b 2)))
                 ((= rd a) (logior #x9002 (ash rd 7) (ash b 2)))))
          ((and code (= rd a) (%small rd) (%small b))
           (logior #x8C01 (ash (- rd 8) 7) (ash code 5) (ash (- b 8) 2))))))

(defun %short-shift (op rd rs n)
  (cond ((or (/= rd rs) (= n 0)) nil)
        ((eq op 'slli) (if (/= rd 0) (%ci 0 2 rd n)))
        ((%small rd) (%ci 4 1 (logior (- rd 8) (if (eq op 'srai) 8 0)) n))))

(defun %short-memory (op r offset base)
  (let ((f3 (case op (lw 2) (flw 3) (sw 6) (fsw 7))))
    (cond ((or (null f3) (< offset 0) (/= (logand offset 3) 0)) nil)
          ((and (= base 2) (< offset 256))
           (if (< f3 4)
               (if (and (eq op 'lw) (= r 0)) nil
                   (logior (ash f3 13) (%field offset 5 1 12) (ash r 7) (%field offset 2 3 4) (%field offset 6 2 2) 2))
               (logior (ash f3 13) (%field offset 2 4 9) (%field offset 6 2 7) (ash r 2) 2)))
          ((and (%small base) (%small r) (< offset 128))
           (logior (ash f3 13) (%field offset 3 3 10) (ash (- base 8) 7) (%field offset 2 1 6) (%field offset 6 1 5)
                   (ash (- r 8) 2))))))

;;; One instruction that isn't a branch, as a number. It is a 16 bit one if its bottom two bits aren't 3.

(defun %i-type (imm rs f3 rd op)
  (unless (fits imm 12) (error "too big for an instruction" imm))
  (logior (%field imm 0 12 20) (ash rs 15) (ash f3 12) (ash rd 7) op))

(defun encode (x)
  (let* ((op (car x)) (codes (get op 'codes)) (a (cadr x)) (b (caddr x)) (c (cadddr x)))
    (case (get op 'kind)
      (r (let ((a (%register a)) (b (%register b)) (c (%register c)))
           (or (%short-r op a b c)
               (logior (ash (cadr codes) 25) (ash c 20) (ash b 15) (ash (car codes) 12) (ash a 7) #x33))))
      (i (let ((a (%register a)) (b (%register b)))
           (or (case op
                 (addi (%short-addi a b c))
                 (andi (if (and (= a b) (%small a) (fits c 6)) (%ci 4 1 (logior (- a 8) 16) c))))
               (%i-type c b (car codes) a #x13))))
      (shift (let ((a (%register a)) (b (%register b)))
               (or (%short-shift op a b c)
                   (logior (ash (cadr codes) 25) (ash c 20) (ash b 15) (ash (car codes) 12) (ash a 7) #x13))))
      (load (let ((a (%register a)) (c (%register c)))
              (or (%short-memory op a b c) (%i-type b c (car codes) a (cadr codes)))))
      (store (let ((a (%register a)) (c (%register c)))
               (or (%short-memory op a b c)
                   (if (fits b 12) nil (error "too far for a store" b))
                   (logior (%field b 5 7 25) (ash a 20) (ash c 15) (ash (car codes) 12) (%field b 0 5 7) (cadr codes)))))
      (f (logior (ash (car codes) 25) (ash (or (caddr codes) (%register c)) 20) (ash (%register b) 15)
                 (ash (cadr codes) 12) (ash (%register a) 7) #x53))
      (t (case op
           (lui (let ((a (%register a)) (n (%word (ash b 12))))
                  (setq n (ash n -12))
                  (if (and (/= a 0) (/= a 2) (/= n 0) (fits n 6)) (%ci 3 1 a n)
                      (logior (%field n 0 20 12) (ash a 7) #x37))))
           (jalr (let ((a (%register a)) (c (%register c)))
                   (if (and (= b 0) (< a 2) (/= c 0)) (logior (if (= a 1) #x9002 #x8002) (ash c 7))
                       (%i-type b c 0 a #x67))))
           (ebreak #x9002)
           (t (error "no such instruction" x)))))))

;;; Branches. The offset is from the instruction, and size is what it has been given : 2, 4 or 8.

(defun %b-type (f3 a b offset)
  (logior (%field offset 12 1 31) (%field offset 5 6 25) (ash b 20) (ash a 15) (ash f3 12) (%field offset 1 4 8)
          (%field offset 11 1 7) #x63))

(defun %j-type (rd offset)
  (logior (%field offset 20 1 31) (%field offset 1 10 21) (%field offset 11 1 20) (%field offset 12 8 12) (ash rd 7) #x6F))

(defun %is-branch (x) (or (eq (car x) 'j) (eq (car x) 'jal) (eq (get (car x) 'kind) 'branch)))

(defun %target (x) (car (last x)))

(defun %has-short-form (x)                              ; beq and bne with zero
  (and (or (eq (car x) 'beq) (eq (car x) 'bne)) (eq (caddr x) 'zero) (%small (%register (cadr x)))))

(defun %branch-size (x offset)
  (cond ((or (eq (car x) 'j) (eq (car x) 'jal))
         (if (and (fits offset 12) (or (eq (car x) 'j) (eq (cadr x) 'ra))) 2 4))
        ((and (fits offset 9) (%has-short-form x)) 2)
        ((fits offset 13) 4)
        (t 8)))

(defun %encode-branch (x offset size)                   ; a list of numbers
  (let ((codes (get (car x) 'codes)))
    (cond ((or (eq (car x) 'j) (eq (car x) 'jal))
           (list (if (= size 2)
                     (logior (if (eq (car x) 'j) #xA001 #x2001) (%field offset 11 1 12) (%field offset 4 1 11)
                             (%field offset 8 2 9) (%field offset 10 1 8) (%field offset 6 1 7) (%field offset 7 1 6)
                             (%field offset 1 3 3) (%field offset 5 1 2))
                     (%j-type (if (eq (car x) 'j) 0 (%register (cadr x))) offset))))
          ((= size 2)
           (list (logior (if (eq (car x) 'beq) #xC001 #xE001) (%field offset 8 1 12) (%field offset 3 2 10)
                         (ash (- (%register (cadr x)) 8) 7) (%field offset 6 2 5) (%field offset 1 2 3) (%field offset 5 1 2))))
          ((= size 4) (list (%b-type (car codes) (%register (cadr x)) (%register (caddr x)) offset)))
          (t (list (%b-type (car (get (cadr codes) 'codes)) (%register (cadr x)) (%register (caddr x)) 8)
                   (%j-type 0 (- offset 4)))))))

;;; li is one or two instructions.

(defun %expand-li (rd n)
  (let ((n (%word n)))
    (if (fits n 12)
        (list `(addi ,rd zero ,n))
        (let* ((low (let ((l (logand n 4095))) (if (< l 2048) l (- l 4096)))) (high (ash (- n low) -12)))
          (if (= low 0) (list `(lui ,rd ,high)) (list `(lui ,rd ,high) `(addi ,rd ,rd ,low)))))))

;;; Everything. Each instruction becomes a vector : the branch or nil, its numbers, its size, and where it
;;; is. Branches start as small as they can be, and grow until they all reach.

(defun %number-size (n) (if (= (logand n 3) 3) 4 2))

(defun assemble (code)                                  ; to a list of (number . bytes), and the total size
  (let ((labels (make-hash-table)) (items nil) (changed t) (at 0))
    (dolist (x code)
      (cond ((symbolp x) (push x items))
            ((%is-branch x) (push (vector x nil 2 0) items))
            ((eq (car x) 'li)
             (dolist (y (%expand-li (cadr x) (caddr x)))
               (let ((n (encode y))) (push (vector nil n (%number-size n) 0) items))))
            (t (let ((n (encode x))) (push (vector nil n (%number-size n) 0) items)))))
    (setq items (nreverse items))
    (while changed
      (setq changed nil) (setq at 0)
      (dolist (i items)
        (if (symbolp i)
            (setf (gethash i labels) at)
            (progn (setf (aref i 3) at) (incf at (aref i 2)))))
      (dolist (i items)
        (when (and (not (symbolp i)) (aref i 0))
          (let ((size (%branch-size (aref i 0) (- (%find-label i labels) (aref i 3)))))
            (when (> size (aref i 2)) (setf (aref i 2) size) (setq changed t))))))
    (let ((result nil))
      (dolist (i items)
        (cond ((symbolp i) nil)
              ((aref i 0)
               (dolist (n (%encode-branch (aref i 0) (- (%find-label i labels) (aref i 3)) (aref i 2)))
                 (push (cons n (%number-size n)) result)))
              (t (push (cons (aref i 1) (aref i 2)) result))))
      (values (nreverse result) at))))

(defun %find-label (item labels)
  (or (gethash (%target (aref item 0)) labels) (error "no such label" (aref item 0))))

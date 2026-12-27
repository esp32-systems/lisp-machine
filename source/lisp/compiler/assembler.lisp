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

;;; Describe instructions that are put together in the same way. Each name is given its kind, and the numbers that
;;; go in it.
;;;
;;;     kind  which way
;;;     rows  each is (name number ...), and the comment above them says what the numbers are
(defmacro define-instructions (kind &rest rows)
  `(dolist (row ',rows)
     (setf (get (car row) 'kind) ',kind)
     (setf (get (car row) 'codes) (cdr row))))

;; name, funct3, funct7

;;; Two registers to a third. The numbers are funct3 and funct7.
(define-instructions r
  (add 0 0) (sub 0 32) (sll 1 0) (slt 2 0) (sltu 3 0) (xor 4 0) (srl 5 0) (sra 5 32) (or 6 0) (and 7 0)
  (mul 0 1) (mulh 1 1) (mulhsu 2 1) (mulhu 3 1) (div 4 1) (divu 5 1) (rem 6 1) (remu 7 1))

;;; A register and a constant to a register. The number is funct3.
(define-instructions i (addi 0) (slti 2) (sltiu 3) (xori 4) (ori 6) (andi 7))

;;; Shifts by a constant. The numbers are funct3 and funct7.
(define-instructions shift (slli 1 0) (srli 5 0) (srai 5 32))
;; name, funct3, major opcode

;;; Loads. The numbers are funct3 and the major opcode.
(define-instructions load (lb 0 3) (lh 1 3) (lw 2 3) (lbu 4 3) (lhu 5 3) (flw 2 7))

;;; Stores. The numbers are funct3 and the major opcode.
(define-instructions store (sb 0 35) (sh 1 35) (sw 2 35) (fsw 2 39))

;;; Branches. They are funct3, and the branch that does the opposite, for one that is too far.
(define-instructions branch (beq 0 bne) (bne 1 beq) (blt 4 bge) (bge 5 blt) (bltu 6 bgeu) (bgeu 7 bltu))
;; name, funct7, then funct3 (7 is the usual rounding), and rs2 if it is fixed

;;; Floats. The numbers are funct7, then funct3 (7 is the usual rounding), and rs2 if it is fixed.
(define-instructions f
  (fadd.s 0 7) (fsub.s 4 7) (fmul.s 8 7) (fdiv.s 12 7) (fsqrt.s 44 7 0) (feq.s 80 2) (flt.s 80 1) (fle.s 80 0)
  (fcvt.w.s 96 1 0) (fcvt.s.w 104 7 0) (fmv.x.w 112 0 0) (fmv.w.x 120 0 0))

;;; A register's number.
;;;
;;;     r  its name, such as a0
(defun %register (r)
  (or (get r 'register) (error "no such register" r)))

;;; Does a number fit in some bits, with a sign ?
;;;
;;;     n     the number
;;;     bits  how many
(defun fits (n bits)
  (let ((top (ash 1 (- bits 1)))) (and (>= n (- top)) (< n top))))

;;; Move some bits of a number, to put an instruction together.
;;;
;;;     n      the number
;;;     from   the lowest bit wanted
;;;     count  how many
;;;     to     where the lowest is to go
(defun %field (n from count to)
  (ash (logand (ash n (- from)) (- (ash 1 count) 1)) to))

;;; Is it one of the eight registers that most 16 bit instructions can use, s0, s1 and a0 to a5 ?
;;;
;;;     r  its number
(defun %small (r) (and (>= r 8) (< r 16)))

;;; The bottom 32 bits of a number, taken as a signed one.
;;;
;;;     n  the number
(defun %word (n)
  (let ((n (logand n #xFFFFFFFF))) (if (< n #x80000000) n (- n #x100000000))))

;;; The 16 bit instructions. Each gives nil if it won't do.

;;; Put together a 16 bit instruction with a register and a 6 bit constant.
;;;
;;;     f3   its top three bits
;;;     op   its bottom two
;;;     rd   the register's number
;;;     imm  the constant
(defun %ci (f3 op rd imm)
  (logior (ash f3 13) (%field imm 5 1 12) (ash rd 7) (%field imm 0 5 2) op))

;;; A 16 bit instruction that does the same as an addi, of which there are five kinds.
;;;
;;;     rd       the register to put it in
;;;     rs       the register to add to
;;;     imm      the constant
;;;     Returns  the instruction, or NIL if there isn't one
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

;;; A 16 bit instruction that does the same as one with three registers. They all put the answer in one of the two
;;; that it came from.
;;;
;;;     op       the instruction's name
;;;     rd       the register to put it in
;;;     a        the first to use
;;;     b        the second
;;;     Returns  the instruction, or NIL if there isn't one
(defun %short-r (op rd a b)
  (let ((code (case op (sub 0) (xor 1) (or 2) (and 3))))
    (when (and (= rd b) (/= rd a) (not (eq op 'sub))) (setq b a) (setq a rd))
    (cond ((eq op 'add)
           (cond ((or (= rd 0) (= b 0)) (if (and (/= rd 0) (/= a 0)) (logior #x8002 (ash rd 7) (ash a 2)) nil))
                 ((= a 0) (logior #x8002 (ash rd 7) (ash b 2)))
                 ((= rd a) (logior #x9002 (ash rd 7) (ash b 2)))))
          ((and code (= rd a) (%small rd) (%small b))
           (logior #x8C01 (ash (- rd 8) 7) (ash code 5) (ash (- b 8) 2))))))

;;; A 16 bit instruction that does the same as a shift.
;;;
;;;     op       the instruction's name
;;;     rd       the register to put it in
;;;     rs       the register to shift
;;;     n        how far
;;;     Returns  the instruction, or NIL if there isn't one
(defun %short-shift (op rd rs n)
  (cond ((or (/= rd rs) (= n 0)) nil)
        ((eq op 'slli) (if (/= rd 0) (%ci 0 2 rd n)))
        ((%small rd) (%ci 4 1 (logior (- rd 8) (if (eq op 'srai) 8 0)) n))))

;;; A 16 bit instruction that does the same as a load or a store. sp can reach 256 bytes, and the small registers
;;; 128.
;;;
;;;     op       the instruction's name
;;;     r        the register to load or store
;;;     offset   how far from the base
;;;     base     the register that has the address
;;;     Returns  the instruction, or NIL if there isn't one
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

;;; Put together a 32 bit instruction with a 12 bit constant.
;;;
;;;     imm  the constant
;;;     rs   the register to use
;;;     f3   funct3
;;;     rd   the register to put it in
;;;     op   the major opcode
(defun %i-type (imm rs f3 rd op)
  (unless (fits imm 12) (error "too big for an instruction" imm))
  (logior (%field imm 0 12 20) (ash rs 15) (ash f3 12) (ash rd 7) op))

;;; Turn one instruction, which isn't a branch or li, into a number.
;;;
;;;     x        the instruction, as a list
;;;     Returns  the number. It is a 16 bit instruction if its bottom two bits aren't both 1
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

;;; Put together a 32 bit branch.
;;;
;;;     f3      funct3
;;;     a       the first register to compare
;;;     b       the second
;;;     offset  how far to go, from the instruction
(defun %b-type (f3 a b offset)
  (logior (%field offset 12 1 31) (%field offset 5 6 25) (ash b 20) (ash a 15) (ash f3 12) (%field offset 1 4 8)
          (%field offset 11 1 7) #x63))

;;; Put together a 32 bit jump.
;;;
;;;     rd      where the return address goes, 0 if it isn't wanted
;;;     offset  how far to go, from the instruction
(defun %j-type (rd offset)
  (logior (%field offset 20 1 31) (%field offset 1 10 21) (%field offset 11 1 20) (%field offset 12 8 12) (ash rd 7) #x6F))

;;; Has an instruction got a label in it ?
;;;
;;;     x  the instruction
(defun %is-branch (x) (or (eq (car x) 'j) (eq (car x) 'jal) (eq (get (car x) 'kind) 'branch)))

;;; The label that it goes to, which is always last.
;;;
;;;     x  the instruction
(defun %target (x) (car (last x)))

;;; Is it a beq or bne with zero, of a small register ? Only those can be 16 bits.
;;;
;;;     x  the instruction
(defun %has-short-form (x)
  (and (or (eq (car x) 'beq) (eq (car x) 'bne)) (eq (caddr x) 'zero) (%small (%register (cadr x)))))

;;; How many bytes a branch needs.
;;;
;;;     x        the instruction
;;;     offset   how far it has to go
;;;     Returns  2 or 4, or 8 for the opposite branch round a jump
(defun %branch-size (x offset)
  (cond ((or (eq (car x) 'j) (eq (car x) 'jal))
         (if (and (fits offset 12) (or (eq (car x) 'j) (eq (cadr x) 'ra))) 2 4))
        ((and (fits offset 9) (%has-short-form x)) 2)
        ((fits offset 13) 4)
        (t 8)))

;;; Turn a branch into numbers.
;;;
;;;     x        the instruction
;;;     offset   how far to go
;;;     size     what it has been given : 2, 4 or 8 bytes. It may be more than it needs
;;;     Returns  a list of one or two numbers
(defun %encode-branch (x offset size)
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

;;; Turn li, which loads any constant, into real instructions.
;;;
;;;     rd       the register
;;;     n        the constant
;;;     Returns  a list of one or two instructions
(defun %expand-li (rd n)
  (let ((n (%word n)))
    (if (fits n 12)
        (list `(addi ,rd zero ,n))
        (let* ((low (let ((l (logand n 4095))) (if (< l 2048) l (- l 4096)))) (high (ash (- n low) -12)))
          (if (= low 0) (list `(lui ,rd ,high)) (list `(lui ,rd ,high) `(addi ,rd ,rd ,low)))))))

;;; Everything. Each instruction becomes a vector : the branch or nil, its numbers, its size, and where it
;;; is. Branches start as small as they can be, and grow until they all reach.

;;; How many bytes an instruction is.
;;;
;;;     n  the instruction, as a number
(defun %number-size (n) (if (= (logand n 3) 3) 4 2))

;;; Turn a function's instructions into numbers. Branches start as small as they can be, and any that doesn't
;;; reach is made bigger, which moves the others, until they all do. They only ever grow, so that ends.
;;;
;;;     code     a list of instructions, and symbols, which are labels
;;;     Returns  a list of (number . bytes), and the total size
(defun assemble (code)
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

;;; Where the label that a branch goes to is.
;;;
;;;     item    the branch, as assemble keeps it
;;;     labels  the hash table of them
(defun %find-label (item labels)
  (or (gethash (%target (aref item 0)) labels) (error "no such label" (aref item 0))))

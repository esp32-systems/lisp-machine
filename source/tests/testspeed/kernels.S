// *******************************************************************************************
// *******************************************************************************************
//
//      Name :      kernels.S
//      Purpose :   Loops like those that compiled Lisp will have, to be timed.
//      Date :      27th December 2026
//      Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
//
// *******************************************************************************************
// *******************************************************************************************
//
//      Each is copied to the memory that it is to run from, so it can't depend on where it is. They are
//      called from C : a0 is how many times, and a1 and a2 are where to work.
//
//      Fixnums have two 0 bits at the bottom, so they are added as they are.
//
#ifdef __riscv
        .text
        .option norelax

        .macro  kernel name
        .balign 4
        .global \name
\name:
        .endm
        .macro  finish name
        .global \name\()_end
\name\()_end:
        .endm
//
//      Add, checking that both are fixnums and that it didn't overflow
//
        kernel  k_add
        li      t0,0
        li      t1,4
1:      or      t2,t0,t1
        andi    t2,t2,3
        bnez    t2,2f
        add     t3,t0,t1
        slt     t4,t3,t0
        slti    t5,t1,0
        bne     t4,t5,2f
        mv      t0,t3
        addi    a0,a0,-1
        bnez    a0,1b
2:      mv      a0,t0
        ret
        finish  k_add
//
//      Fibonacci, as Lisp would : a call goes through the function's cell (a1), and says how many arguments
//
        kernel  k_fib
        addi    sp,sp,-16
        sw      ra,0(sp)
        sw      s1,4(sp)
        mv      s1,a1
        slli    a0,a0,2
        li      t0,1
        lla     t1,3f
        sw      t1,0(s1)
        jalr    t1
        lw      ra,0(sp)
        lw      s1,4(sp)
        addi    sp,sp,16
        srai    a0,a0,2
        ret
        .balign 4
3:      li      t2,1
        bne     t0,t2,5f
        addi    sp,sp,-16
        sw      ra,0(sp)
        sw      a0,4(sp)
        andi    t1,a0,3
        bnez    t1,5f
        li      t1,8
        blt     a0,t1,4f
        addi    a0,a0,-4
        li      t0,1
        lw      t1,0(s1)
        jalr    t1
        sw      a0,8(sp)
        lw      a0,4(sp)
        addi    a0,a0,-8
        li      t0,1
        lw      t1,0(s1)
        jalr    t1
        lw      t1,8(sp)
        or      t2,a0,t1
        andi    t2,t2,3
        bnez    t2,5f
        add     t3,a0,t1
        slt     t4,t3,a0
        slti    t5,t1,0
        bne     t4,t5,5f
        mv      a0,t3
4:      lw      ra,0(sp)
        addi    sp,sp,16
        ret
5:      ebreak
        finish  k_fib
//
//      Make conses from a1 to a2, over and over
//
        kernel  k_cons
        mv      t0,a1
        li      t1,0
1:      addi    t3,t0,8
        bltu    a2,t3,2f
        sw      a0,0(t0)
        sw      t1,4(t0)
        addi    t1,t0,1
        mv      t0,t3
        addi    a0,a0,-1
        bnez    a0,1b
        mv      a0,t1
        ret
2:      mv      t0,a1
        j       1b
        finish  k_cons
//
//      Go down a list, adding what is in it
//
        kernel  k_walk
        li      t1,0
1:      lw      t0,0(a1)
        lw      a1,4(a1)
        add     t1,t1,t0
        addi    a0,a0,-1
        bnez    a0,1b
        mv      a0,t1
        ret
        finish  k_walk
//
//      Read, and write, a0 lots of 32 bytes from a1 on
//
        kernel  k_read
1:      lw      t0,0(a1)
        lw      t1,4(a1)
        lw      t2,8(a1)
        lw      t3,12(a1)
        lw      t0,16(a1)
        lw      t1,20(a1)
        lw      t2,24(a1)
        lw      t3,28(a1)
        addi    a1,a1,32
        addi    a0,a0,-1
        bnez    a0,1b
        ret
        finish  k_read

        kernel  k_write
1:      sw      a2,0(a1)
        sw      a2,4(a1)
        sw      a2,8(a1)
        sw      a2,12(a1)
        sw      a2,16(a1)
        sw      a2,20(a1)
        sw      a2,24(a1)
        sw      a2,28(a1)
        addi    a1,a1,32
        addi    a0,a0,-1
        bnez    a0,1b
        ret
        finish  k_write
#endif

// *******************************************************************************************
//
//      Name :      riscv_test.h
//      Purpose :   What the published RISC-V tests need around them, for riscvtest.c : a0 is 0 if it
//                  passed, or the number of the test that didn't, and then ecall.
//      Date :      27th December 2026
//      Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
//
// *******************************************************************************************

#define RVTEST_RV32U
#define RVTEST_RV32UF
#define TESTNUM             gp
#define RVTEST_CODE_BEGIN   .section .text.init;.globl _start;_start: li TESTNUM,0;
#define RVTEST_CODE_END     unimp
#define RVTEST_PASS         li a0,0;ecall
#define RVTEST_FAIL         mv a0,TESTNUM;ecall
#define RVTEST_DATA_BEGIN   .align 4;
#define RVTEST_DATA_END     .align 4;

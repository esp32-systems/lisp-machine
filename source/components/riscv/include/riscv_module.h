// *******************************************************************************************
// *******************************************************************************************
//
//      Name :      riscv_module.h
//      Purpose :   A RISC-V processor in software, RV32IMAFC, so that the PC runs the code that the board does.
//      Date :      27th December 2026
//      Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
//
// *******************************************************************************************
// *******************************************************************************************
//
//      It is only used on the PC. The board runs the code itself.
//
//      Memory is some blocks of the PC's, each at an address of the board's. Everything outside them
//      stops it. Jumping to an address below RV_KERNEL_TOP stops it too : that is how compiled code calls
//      C. Whoever is running it does what was asked, and puts ra in pc.
//

#pragma once
#include <stdint.h>
#include <stdbool.h>

typedef struct {
    uint32_t x[32];
    uint32_t f[32];                                                                 // Single floats, as their bits
    uint32_t pc;   
    uint32_t roundingMode;                                                          // frm
    uint32_t reserved;                                                              // lr.w's address, 1 if there is none
    uint32_t badAddress;                                                            // For RV_BADADDRESS
    uint64_t count;                                                                 // Instructions done, ever
} RISCV;

typedef enum {
    RV_LIMIT,                                                                       // It has done as many as it was asked to
    RV_KERNEL,                                                                      // pc is below RV_KERNEL_TOP, and ra is where to go back to
    RV_ECALL,                                                                       // pc is after it
    RV_EBREAK,                                                                      // pc is at it, as for the next two
    RV_ILLEGAL,
    RV_BADADDRESS
} RVSTOP;

#define RV_KERNEL_TOP       (0x1000)
#define RV_SPARE            (4)                                                     // Bytes that a block has after its end, as it may be read past

bool RVAddMemory(uint32_t address,uint32_t size,void *block);                       // 4 at most. The first is the quickest
void *RVAddress(uint32_t address,uint32_t size);                                    // Where that is on the PC, or NULL
void RVReset(RISCV *r);                                                             // Everything is 0
RVSTOP RVRun(RISCV *r,uint64_t limit);                                              // Run up to that many instructions

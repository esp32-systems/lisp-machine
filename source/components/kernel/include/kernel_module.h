// *******************************************************************************************
// *******************************************************************************************
//
//      Name :      kernel_module.h
//      Purpose :   What compiled Lisp stands on : memory, the collector, catch and throw, and starting a world.
//      Date :      27th December 2026
//      Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
//
// *******************************************************************************************
// *******************************************************************************************
//
//      documents/development/design.md describes all of it. The order of the KER_ numbers, and the
//      offsets in the thread, are also in source/lisp/compiler/generate.lisp.
//

#pragma once
#include <stdint.h>
#include <stdbool.h>

#define KER_CODE            (0x48C00000u)                                           // NIL, and then all the code. It never moves
#define KER_CODE_SIZE       (0x00400000u)                                           // 4MB
#define KER_OLD             (0x49000000u)                                           // Old objects : two halves of 8MB. Cards need it to be a multiple of 16MB
#define KER_HALF            (0x00800000u)
#define KER_NEW_SIZE        (0x00020000u)                                           // New objects : 128K of internal RAM
#define KER_STACK_SIZE      (0x00010000u)                                           // The thread, then its stack
#define KER_NIL             (KER_CODE)
#define KER_UNBOUND         (10)

typedef struct {                                                                    // The world file starts with this. Then the code, and the old objects
    char     name[8];
    uint32_t version;                                                               // KER_VERSION
    uint32_t codeSize,oldSize;                                                      // In bytes
    uint32_t start;                                                                 // The function to call
    uint32_t root;                                                                  // Whatever else must be kept
} KERWORLD;

#define KER_NAME            "LISPWRLD"
#define KER_VERSION         (1)

bool KERInitialise(void);                                                           // Get the memory
bool KERLoadWorld(const char *name);                                                // false if it isn't one
int KERRun(void);                                                                   // Run it, until it ends. The number that it ended with
void KERCollectAlways(bool isAlways);                                               // Collect whenever anything is made, to find mistakes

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
#define KER_OLD             (0x49000000u)                                           // Old objects : two halves. Cards need it to be a multiple of 16MB
#define KER_HALF            (0x00780000u)                                           // 7.5MB. The board's memory allocator rounds the whole up to 512K, and has to find that
#define KER_NEW_SIZE        (0x00020000u)                                           // New objects : 128K of internal RAM
#define KER_THREAD_SIZE     (0x00000400u)                                           // What a thread has that isn't its stack
#define KER_STACK_SIZE      (0x00010000u)                                           // Its stack, of which the kernel uses the bottom
#define KER_NIL             (KER_CODE)
#define KER_UNBOUND         (10)

typedef struct {                                                                    // The world file starts with this. Then the code, and the old objects
    char     name[8];
    uint32_t version;                                                               // KER_VERSION
    uint32_t codeSize,oldSize;                                                      // In bytes
    uint32_t start;                                                                 // The function to call
    uint32_t root;                                                                  // Whatever else must be kept
    uint32_t handler;                                                               // The function that errors go to, or 0
    uint32_t collections;                                                           // How many there had been, as a fixnum, which hash tables remember
} KERWORLD;

#define KER_NAME            "LISPWRLD"
#define KER_VERSION         (2)

bool KERInitialise(void);                                                           // Get the memory
bool KERLoadWorld(const char *name);                                                // false if it isn't one
bool KERLoadWorldFrom(const void *world,uint32_t size);                             // The same, from memory
void KERSetStorage(const char *folder);                                             // Where files whose names start with / are
void KERStart(void);                                                                // Start the world that was loaded
bool KERUpdate(uint64_t limit);                                                     // Do up to that many instructions, on the PC. The board does it all the time. false if it has ended
int KERRun(void);                                                                   // Both, until it ends. The number that it ended with

#define KER_NOTHING         (-2)                                                    // Nothing has been typed yet
void KERSetText(void (*write)(int),int (*read)(void));                              // What characters go to, and come from. Lisp's task calls them
//
//      Everything about the machine that isn't Lisp's own goes through one function : an operation, numbers that
//      it can change, and NULL or a string's bytes. Lisp's task calls it.
//
#define KER_NO_DEVICE       (INT32_MIN)                                             // There is no such operation, or it can't be done : Lisp gets NIL
#define KER_DEVICE_NUMBERS  (256)                                                   // The most
typedef int32_t (*KERDEVICE)(int operation,int32_t *numbers,int count,uint8_t *data,uint32_t size);
void KERSetDevice(KERDEVICE f);

void KERCollectAlways(bool isAlways);                                               // Collect whenever anything is made, to find mistakes

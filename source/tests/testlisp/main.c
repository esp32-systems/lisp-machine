// *******************************************************************************************
// *******************************************************************************************
//
//      Name :      main.c
//      Purpose :   Runs a Lisp world that is part of the program : the runtime's tests, and timing.
//      Date :      27th December 2026
//      Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
//
// *******************************************************************************************
// *******************************************************************************************
//
//      It is the same file that the PC runs, build/test/runtime.world. make -C source/lisp runtime makes it.
//

#include "lispm.h"
#include "kernel_module.h"

#ifdef RUNTIME
int MAINPROGRAM(void) { return (KERInitialise() && KERLoadWorld("build/test/runtime.world")) ? KERRun() : 1; }
#else

extern const uint8_t world[] asm("_binary_runtime_world_start"),worldEnd[] asm("_binary_runtime_world_end");

int MAINPROGRAM(void) {
    const bool isReady = KERInitialise();
    while (true) {
        COMWait(3000);
        if (!isReady || !KERLoadWorldFrom(world,worldEnd - world)) { LOG("The world can't be loaded.");continue; }
        const uint32_t from = COMClock();
        const int result = KERRun();
        LOG("Lisp ended with %d after %dms.",result,(int)(COMClock() - from));
    }
}
#endif

// *******************************************************************************************
// *******************************************************************************************
//
//      Name :      main.c
//      Purpose :   The Lisp machine : options, starting up, and the main loop.
//      Date :      27th December 2026
//      Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
//
// *******************************************************************************************
// *******************************************************************************************
//
//      -display <mode>     The display's size : 1024x768
//      -frames <n>         Stop after so many
//      -first              Start with the first world, not the one that was saved
//      -screenshot <file>  Save the picture then (a PPM file on the PC)
//
//      There is a plain text screen (console.c) until Lisp starts its windows, and after it has ended.
//

#include "lispm.h"
#include <string.h>
#include <stdlib.h>
#include "kernel_module.h"
#include "console.h"
#include "devices.h"

#define SLICE               (1000000)                                               // Instructions that the PC does between looking at everything else
#define FRAME_MS            (16)

static bool _Save(const char *name) {
    FILE *f = fopen(name,"wb");
    if (f == NULL) return false;
    fprintf(f,"P6\n%d %d\n255\n",DSP_WIDTH,DSP_HEIGHT);
    for (int y = 0;y < DSP_HEIGHT;y++) for (int x = 0;x < DSP_WIDTH;x++) {
        const uint32_t c = DSPGetPixel(x,y);
        fputc(c >> 16,f);fputc(c >> 8,f);fputc(c,f);
    }
    return fclose(f) == 0;
}

/**
 * @brief      Load the world that was saved on the storage. If there isn't one, or -first was given, it is the
 *             first one, which is part of the board's program, and a file next to the PC's.
 */
#ifdef RUNTIME
static bool _FirstWorld(void) {
    char name[400];
    snprintf(name,sizeof(name),"%slispm.world",SYSProgramDirectory());
    return KERLoadWorld(name);
}
#else
extern const uint8_t world[] asm("_binary_lispm_world_start"),worldEnd[] asm("_binary_lispm_world_end");
static bool _FirstWorld(void) { return KERLoadWorldFrom(world,worldEnd - world); }
#endif

static bool _LoadWorld(bool isFirst) {
    char name[500];
    snprintf(name,sizeof(name),"%s/lisp-machine/world",STGFolder());
    KERSetStorage(STGFolder());
    if (STGIsAvailable()) FSCreateDirectory("/software"),FSCreateDirectory("/software/lisp-machine"); // (It may be there already)
    return (!isFirst && KERLoadWorld(name)) || _FirstWorld();
}

/**
 * @brief      The display's size, if it is in the settings that settings.lisp keeps. It has to be known before Lisp starts.
 */
static void _SetDisplay(void) {
    char name[500],text[1000],size[12];
    snprintf(name,sizeof(name),"%s/lisp-machine/settings",STGFolder());
    FILE *f = STGIsAvailable() ? fopen(name,"rb") : NULL;
    if (f == NULL) return;
    text[fread(text,1,sizeof(text) - 1,f)] = '\0';
    fclose(f);
    const char *at = strstr(text,":DISPLAY \"");
    if (at != NULL && sscanf(at,":DISPLAY \"%11[0-9x]\"",size) == 1) DSPSetModeText(size);
}

int MAINPROGRAM(void) {
    int frames = 0,wanted = 0;
    const char *picture = NULL;
    bool isFirst = false,hasSize = false;
    for (int i = 0;i < COMArgumentCount();i++) if (strcmp(COMArgument(i),"-first") == 0) isFirst = true;
    for (int i = 0;i + 1 < COMArgumentCount();i++) {
        const char *option = COMArgument(i),*value = COMArgument(i + 1);
        if (strcmp(option,"-display") == 0 && !DSPSetModeText(value)) { LOG("The display can't be %s",value);return 1; }
        if (strcmp(option,"-display") == 0) hasSize = true;
        if (strcmp(option,"-frames") == 0) wanted = atoi(value);
        if (strcmp(option,"-screenshot") == 0) picture = value;
    }
    const bool hasMemory = KERInitialise();                                         // First, as it has to have certain addresses
    STGInitialise();
    if (!hasSize) _SetDisplay();
    DSPInitialise();
    HIDInitialise();
    SNDInitialise();
    NETInitialise();
    CONInitialise();
    DEVInitialise();
    bool isRunning = hasMemory && _LoadWorld(isFirst);
    if (isRunning) KERStart(); else CONWrite("The world can't be loaded.\n");
    LOG("Lisp machine started : %d x %d, %uK of internal RAM free",DSP_WIDTH,DSP_HEIGHT,(unsigned)COMGetFreeSystemMemory() / 1024);
    uint32_t next = COMClock();
    bool hadWindows = false;
    while (COMAppRunning() && (wanted == 0 || frames < wanted)) {
        CTLUpdate();
        if (isRunning && !KERUpdate(SLICE)) { isRunning = false;DEVLispHasEnded();CONEmpty();CONWrite("\nLisp has ended.\n"); }
        DEVUpdate();
        if (hadWindows && !DEVHasWindows()) CONShow();
        hadWindows = DEVHasWindows();
        if (hadWindows) CONEmpty(); else CONUpdate();
        if (COMClock() >= next) { frames++;next += FRAME_MS; }
        COMUpdate();
        COMWait(1);
    }
    return (picture == NULL || _Save(picture)) ? 0 : 1;
}

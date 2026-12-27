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
//      -display <mode>     The display's size and depth : 1024x768x24
//      -frames <n>         Stop after so many
//      -screenshot <file>  Save the picture then (a PPM file on the PC)
//
//      There is no Lisp yet (documents/development/plans.md). It starts the hardware, and says what there is.
//

#include "lispm.h"
#include <string.h>
#include <stdlib.h>

#define PAPER               (0x102030)
#define INK                 (0xE0E0E0)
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

static void _Welcome(void) {
    char text[80];
    DSPFillRect(0,0,DSP_WIDTH,DSP_HEIGHT,PAPER);
    DSPText(40,40,4,"Lisp machine",INK);
    snprintf(text,sizeof(text),"Display : %d x %d, %d bit",DSP_WIDTH,DSP_HEIGHT,DSP_BITS);
    DSPText(40,100,2,text,INK);
    snprintf(text,sizeof(text),"Internal memory free : %dK",(int)(COMGetFreeSystemMemory() / 1024));
    DSPText(40,124,2,text,INK);
    DSPText(40,172,2,"There is no world to load yet.",INK);
    DSPFlush(0,DSP_HEIGHT);
}

int MAINPROGRAM(void) {
    int frames = 0,wanted = 0;
    const char *picture = NULL;
    for (int i = 0;i + 1 < COMArgumentCount();i++) {
        const char *option = COMArgument(i),*value = COMArgument(i + 1);
        if (strcmp(option,"-display") == 0 && !DSPSetModeText(value)) { LOG("The display can't be %s",value);return 1; }
        if (strcmp(option,"-frames") == 0) wanted = atoi(value);
        if (strcmp(option,"-screenshot") == 0) picture = value;
    }
    STGInitialise();
    DSPInitialise();
    HIDInitialise();
    SNDInitialise();
    NETInitialise();
    _Welcome();
    LOG("Lisp machine started : %d x %d x %d",DSP_WIDTH,DSP_HEIGHT,DSP_BITS);
    uint32_t next = COMClock();
    while (COMAppRunning() && (wanted == 0 || frames < wanted)) {
        CTLUpdate();
        if (COMClock() >= next) { frames++;next += FRAME_MS; }
        COMUpdate();
        COMWait(1);
    }
    return (picture == NULL || _Save(picture)) ? 0 : 1;
}

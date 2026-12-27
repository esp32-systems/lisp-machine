// *******************************************************************************************
// *******************************************************************************************
//
//      Name :      main.c
//      Purpose :   Display test, at any size and depth.
//      Date :      11th December 2026
//      Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
//
// *******************************************************************************************
// *******************************************************************************************
//
//      -display <mode>     Such as 1024x768x24
//      -frames <n>         Stop after so many
//      -screenshot <file>  Save the picture then (a PPM file on the PC)
//
//      The picture : a white frame round the very edge (all four sides must be seen), bars of the
//      main colours, ramps of red, green, blue and grey (which show the steps of 16 bit colour), a
//      grid of single pixels, which blurs if the monitor isn't showing it dot for dot, and a block
//      that moves. The rate of updates is logged, with what the display says that its own is.
//

#include "lispm.h"
#include <string.h>
#include <stdlib.h>

#define PAPER               (0x000040)
static const uint32_t bars[] = { 0xFF0000,0x00FF00,0x0000FF,0xFFFFFF,0xFFFF00,0x00FFFF,0xFF00FF,0x808080 };
static const uint32_t ramps[] = { 0x010000,0x000100,0x000001,0x010101 };

static void _Picture(void) {
    const int w = DSP_WIDTH,h = DSP_HEIGHT,cell = w / 10;
    char text[64];
    DSPFillRect(0,0,w,h,0xFFFFFF);
    DSPFillRect(2,2,w - 4,h - 4,PAPER);
    for (int i = 0;i < 8;i++) DSPFillRect(cell + i * cell,h / 12,cell - 8,h / 4,bars[i]);
    for (int r = 0;r < 4;r++) {
        for (int x = 0;x < cell * 8;x++) DSPFillRect(cell + x,h * 5 / 12 + r * h / 20,1,h / 20 - 4,ramps[r] * (x * 255 / (cell * 8 - 1)));
    }
    for (int y = 0;y < 64;y++) for (int x = y & 1;x < 256;x += 2) DSPSetPixel(cell + x,h * 2 / 3 + y,0xFFFFFF);
    snprintf(text,sizeof(text),"%d x %d, %d bit",w,h,DSP_BITS);
    DSPText(cell + 280,h * 2 / 3,3,text,0xFFFFFF);
    DSPText(cell + 280,h * 2 / 3 + 40,1,"The quick brown fox (jumps) over the lazy dog : 0123456789",0xFFFFFF);
    DSPFlush(0,h);
}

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

int MAINPROGRAM(void) {
    int frames = 0,wanted = 0,x = 2,second = 0;
    const char *picture = NULL;
    #ifdef TEST_MODE
    DSPSetModeText(TEST_MODE);                                                      // The board has no options : make upload MODE=1024x768x24
    #endif
    for (int i = 0;i + 1 < COMArgumentCount();i++) {
        const char *option = COMArgument(i),*value = COMArgument(i + 1);
        if (strcmp(option,"-display") == 0 && !DSPSetModeText(value)) { LOG("It can't be %s",value);return 1; }
        if (strcmp(option,"-frames") == 0) wanted = atoi(value);
        if (strcmp(option,"-screenshot") == 0) picture = value;
    }
    DSPInitialise();
    _Picture();
    const int y = DSP_HEIGHT * 5 / 6;
    uint32_t next = COMClock() + 1000;
    while (COMAppRunning() && (wanted == 0 || frames < wanted)) {
        DSPFillRect(x,y,40,40,PAPER);                                               // Move the block
        x = (x + 4) % (DSP_WIDTH - 44) + 2;
        DSPFillRect(x,y,40,40,0xFFFF00);
        DSPFlush(y,40);
        frames++;second++;
        if (COMClock() >= next) {
            uint64_t at;
            uint32_t period = 0;
            DSPGetSync(&at,&period);
            LOG("%d x %d x %d : %d updates in a second, a frame is %dus",DSP_WIDTH,DSP_HEIGHT,DSP_BITS,second,(int)period);
            second = 0;next += 1000;
        }
        CTLUpdate();
        COMUpdate();
        COMWait(16);
    }
    return (picture == NULL || _Save(picture)) ? 0 : 1;
}

// *******************************************************************************************
// *******************************************************************************************
//
//      Name :      draw.c
//      Purpose :   Display : its size, and simple drawing. The same on the board and the PC.
//      Date :      11th December 2026
//      Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
//
// *******************************************************************************************
// *******************************************************************************************

#include <string.h>
#include <stdio.h>
#include "display_module.h"

DSPMODE dspMode = { 1280,720,1280 * DSP_BYTES_PER_PIXEL };

/**
 * @brief      Choose the size. Use it before DSPInitialise().
 *
 * @return     false if it can't be shown, and nothing has changed.
 */
bool DSPSetMode(int width,int height) {
    if (!DSPIsPossible(width,height)) return false;
    dspMode = (DSPMODE){ width,height,width * DSP_BYTES_PER_PIXEL };
    return true;
}

bool DSPSetModeText(const char *text) {
    int width = 0,height = 0;
    return text != NULL && sscanf(text,"%dx%d",&width,&height) == 2 && DSPSetMode(width,height);
}

static inline void _Put(uint8_t *p,uint32_t rgb) { p[0] = rgb;p[1] = rgb >> 8;p[2] = rgb >> 16; }

/**
 * @brief      Write one pixel. It is not flushed.
 */
void DSPSetPixel(int x,int y,uint32_t rgb) {
    if (x < 0 || y < 0 || x >= DSP_WIDTH || y >= DSP_HEIGHT) return;
    _Put(DSPGetFrameBuffer() + y * DSP_STRIDE + x * DSP_BYTES_PER_PIXEL,rgb);
}

uint32_t DSPGetPixel(int x,int y) {
    if (x < 0 || y < 0 || x >= DSP_WIDTH || y >= DSP_HEIGHT) return 0;
    const uint8_t *p = DSPGetFrameBuffer() + y * DSP_STRIDE + x * DSP_BYTES_PER_PIXEL;
    return p[0] | (p[1] << 8) | (p[2] << 16);
}

/**
 * @brief      Fill a rectangle, clipped to the display. It is not flushed.
 */
void DSPFillRect(int x,int y,int w,int h,uint32_t rgb) {
    if (x < 0) { w += x;x = 0; }
    if (y < 0) { h += y;y = 0; }
    if (x + w > DSP_WIDTH) w = DSP_WIDTH - x;
    if (y + h > DSP_HEIGHT) h = DSP_HEIGHT - y;
    if (w <= 0 || h <= 0) return;
    const int size = DSP_BYTES_PER_PIXEL;
    uint8_t *first = DSPGetFrameBuffer() + y * DSP_STRIDE + x * size;
    for (int i = 0;i < w;i++) _Put(first + i * size,rgb);                           // One line,
    for (int j = 1;j < h;j++) memcpy(first + j * DSP_STRIDE,first,w * size);        // copied down.
}

/**
 * @brief      Text in the common font, 5 x 7 in a cell of 6 x 8, for before Lisp has started.
 */
void DSPText(int x,int y,int scale,const char *text,uint32_t rgb) {
    for (;*text != '\0';text++,x += 6 * scale) {
        const uint8_t *glyph = commonFont + (((*text < 0x20 || *text > 0x7E) ? '?' : *text) - 0x20) * 5;
        for (int i = 0;i < 5 * 8;i++) {
            if (glyph[i / 8] & (1 << (i & 7))) DSPFillRect(x + i / 8 * scale,y + (i & 7) * scale,scale,scale,rgb);
        }
    }
}

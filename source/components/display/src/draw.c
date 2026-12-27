// *******************************************************************************************
// *******************************************************************************************
//
//      Name :      draw.c
//      Purpose :   Display : its size and depth, colours, and simple drawing. The same on the board and the PC.
//      Date :      11th December 2026
//      Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
//
// *******************************************************************************************
// *******************************************************************************************

#include <string.h>
#include <stdio.h>
#include "display_module.h"

DSPMODE dspMode = { 1280,720,24,1280 * 3 };

/**
 * @brief      Choose the size and depth. Use it before DSPInitialise().
 *
 * @return     false if it can't be shown, and nothing has changed.
 */
bool DSPSetMode(int width,int height,int bits) {
    if ((bits != 16 && bits != 24) || !DSPIsPossible(width,height,bits)) return false;
    dspMode = (DSPMODE){ width,height,bits,width * bits / 8 };
    return true;
}

bool DSPSetModeText(const char *text) {
    int width = 0,height = 0,bits = DSP_BITS;
    return text != NULL && sscanf(text,"%dx%dx%d",&width,&height,&bits) >= 2 && DSPSetMode(width,height,bits);
}

uint32_t DSPToPixel(uint32_t rgb) {
    if (DSP_BITS == 24) return rgb;
    return ((rgb >> 8) & 0xF800) | ((rgb >> 5) & 0x07E0) | ((rgb >> 3) & 0x001F);
}

/**
 * @brief      A pixel's colour. The top bits are copied to those that 16 bit hasn't got, so white is white.
 */
uint32_t DSPToColour(uint32_t pixel) {
    if (DSP_BITS == 24) return pixel;
    const uint32_t r = (pixel >> 11) & 31,g = (pixel >> 5) & 63,b = pixel & 31;
    return ((r << 3 | r >> 2) << 16) | ((g << 2 | g >> 4) << 8) | (b << 3 | b >> 2);
}

static inline void _Put(uint8_t *p,uint32_t pixel) {
    p[0] = pixel;p[1] = pixel >> 8;
    if (DSP_BITS == 24) p[2] = pixel >> 16;
}

/**
 * @brief      Write one pixel. It is not flushed.
 */
void DSPSetPixel(int x,int y,uint32_t rgb) {
    if (x < 0 || y < 0 || x >= DSP_WIDTH || y >= DSP_HEIGHT) return;
    _Put(DSPGetFrameBuffer() + y * DSP_STRIDE + x * DSP_BYTES_PER_PIXEL,DSPToPixel(rgb));
}

uint32_t DSPGetPixel(int x,int y) {
    if (x < 0 || y < 0 || x >= DSP_WIDTH || y >= DSP_HEIGHT) return 0;
    const uint8_t *p = DSPGetFrameBuffer() + y * DSP_STRIDE + x * DSP_BYTES_PER_PIXEL;
    return DSPToColour(p[0] | (p[1] << 8) | ((DSP_BITS == 24) ? p[2] << 16 : 0));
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
    const uint32_t pixel = DSPToPixel(rgb);
    const int size = DSP_BYTES_PER_PIXEL;
    uint8_t *first = DSPGetFrameBuffer() + y * DSP_STRIDE + x * size;
    for (int i = 0;i < w;i++) _Put(first + i * size,pixel);                         // One line,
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

#pragma once
#include "blitter_module.h"

typedef struct {
    int height,width,baseline;                                                      // width is 0 if each character has its own
    const uint8_t *data;                                                            // 4 bits a pixel, a line at a time
    const uint16_t *where;                                                          // Each character's place in that
    const uint8_t *widths;                                                          // 0 : there is no such character
    int size;
} BLTFONT;

extern const BLTFONT bltFonts[BLT_FONTS];

bool MOVInitialise(void);                                                           // move.c : rectangles, by DMA
void MOVRect(uint8_t *to,int toStride,const uint8_t *from,int fromStride,int bytes,int rows);
void MOVWait(void);

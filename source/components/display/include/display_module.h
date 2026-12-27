// *******************************************************************************************
// *******************************************************************************************
//
//      Name :      display_module.h
//      Purpose :   Display : a frame buffer whose size and depth are chosen before it is started.
//      Date :      11th December 2026
//      Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
//
// *******************************************************************************************
// *******************************************************************************************
//
//      Nothing may take the size or the depth for granted. Choose them with DSPSetMode() before
//      DSPInitialise(), and then use DSP_WIDTH and the others, which are whatever was chosen.
//
//      A colour is always $RRGGBB here. A pixel is what is in the frame buffer : in 16 bit, a
//      word of 5 bits of red, 6 of green and 5 of blue ; in 24 bit, three bytes, blue, green and
//      red. DSPToPixel() and DSPToColour() are the only things that need know that.
//

#pragma once
#include <stdint.h>
#include <stdbool.h>

#include "common_module.h"

typedef struct {
    int width,height;                                                               // In pixels
    int bits;                                                                       // Of a pixel : 16 or 24
    int stride;                                                                     // Bytes from one line to the next
} DSPMODE;

extern DSPMODE dspMode;                                                             // (Only DSPSetMode() changes it.)
#define DSP_WIDTH           (dspMode.width)                                         // Pixels across
#define DSP_HEIGHT          (dspMode.height)                                        // Lines down
#define DSP_BITS            (dspMode.bits)                                          // 16 or 24
#define DSP_BYTES_PER_PIXEL (dspMode.bits / 8)                                      // 2 or 3
#define DSP_STRIDE          (dspMode.stride)                                        // Bytes from one line to the next

bool DSPSetMode(int width,int height,int bits);                                     // Before it is started. false : it can't, and is as it was
bool DSPSetModeText(const char *text);                                              // The same, as "1024x768x16" or "1024x768"
bool DSPIsPossible(int width,int height,int bits);                                  // Whether the hardware can show that
APIX void DSPInitialise(void);                                                      // Start the display, all black.
bool DSPGetSync(uint64_t *at,uint32_t *period);                                     // When its last frame began, and how long
                                                                                    // one is, in microseconds. false : not known
uint32_t DSPGetFrames(void);                                                        // How many frames it has shown, ever (0 on the PC)
APIX uint8_t *DSPGetFrameBuffer(void);                                              // The frame buffer, which is shown.
APIX void DSPFlush(int y,int lines);                                                // Make lines written show (cache).
uint32_t DSPToPixel(uint32_t rgb);                                                  // A colour, as this depth's pixel
uint32_t DSPToColour(uint32_t pixel);                                               // and back, as near as it can be
APIX void DSPSetPixel(int x,int y,uint32_t rgb);                                    // Write one pixel, $RRGGBB (not flushed).
APIX uint32_t DSPGetPixel(int x,int y);                                             // Read one, $RRGGBB
APIX void DSPFillRect(int x,int y,int w,int h,uint32_t rgb);                        // Fill a rectangle (not flushed).
void DSPText(int x,int y,int scale,const char *text,uint32_t rgb);                  // The small built in font (not flushed) : 6 x 8, times scale

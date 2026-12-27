// *******************************************************************************************
// *******************************************************************************************
//
//      Name :      display_module.h
//      Purpose :   Display : a 24 bit frame buffer, whose size is chosen before it is started.
//      Date :      11th December 2026
//      Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
//
// *******************************************************************************************
// *******************************************************************************************
//
//      Nothing may take the size for granted. Choose it with DSPSetMode() before DSPInitialise(),
//      and then use DSP_WIDTH and the others, which are whatever was chosen.
//
//      A colour is always $RRGGBB. A pixel in the frame buffer is three bytes : blue, green and red.
//      The board can't show anything else (documents/development/hardware.md).
//

#pragma once
#include <stdint.h>
#include <stdbool.h>

#include "common_module.h"

typedef struct {
    int width,height;                                                               // In pixels
    int stride;                                                                     // Bytes from one line to the next
} DSPMODE;

extern DSPMODE dspMode;                                                             // (Only DSPSetMode() changes it.)
#define DSP_WIDTH           (dspMode.width)                                         // Pixels across
#define DSP_HEIGHT          (dspMode.height)                                        // Lines down
#define DSP_BYTES_PER_PIXEL (3)                                                     // Blue, green, red
#define DSP_STRIDE          (dspMode.stride)                                        // Bytes from one line to the next

bool DSPSetMode(int width,int height);                                              // Before it is started. false : it can't, and is as it was
bool DSPSetModeText(const char *text);                                              // The same, as "1024x768"
bool DSPIsPossible(int width,int height);                                           // Whether the hardware can show that
APIX void DSPInitialise(void);                                                      // Start the display, all black.
bool DSPGetSync(uint64_t *at,uint32_t *period);                                     // When its last frame began, and how long
                                                                                    // one is, in microseconds. false : not known
uint32_t DSPGetFrames(void);                                                        // How many frames it has shown, ever (0 on the PC)
APIX uint8_t *DSPGetFrameBuffer(void);                                              // The frame buffer, which is shown.
APIX void DSPHasChanged(void);                                                      // Something other than the CPU wrote to it.
APIX void DSPFlush(int y,int lines);                                                // Make lines written show (cache).
APIX void DSPSetPixel(int x,int y,uint32_t rgb);                                    // Write one pixel, $RRGGBB (not flushed).
APIX uint32_t DSPGetPixel(int x,int y);                                             // Read one, $RRGGBB
APIX void DSPFillRect(int x,int y,int w,int h,uint32_t rgb);                        // Fill a rectangle (not flushed).
void DSPText(int x,int y,int scale,const char *text,uint32_t rgb);                  // The small built in font (not flushed) : 6 x 8, times scale

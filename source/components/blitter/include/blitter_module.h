// *******************************************************************************************
// *******************************************************************************************
//
//      Name :      blitter_module.h
//      Purpose :   Drawing on the display : fill, copy, text, lines, pictures, and the pointer.
//      Date :      27th December 2026
//      Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
//
// *******************************************************************************************
// *******************************************************************************************
//
//      Everything here goes into a queue, and comes out in order. On the board core 1 works through it, while
//      Lisp carries on. The PC does it at once. The pixels are the same.
//
//      One task may draw (Lisp's). Another may move the pointer. While this is in use nothing else may write to
//      the frame buffer.
//
//      Colours are $RRGGBB. Positions are on the display, and everything is cut to the clip, which is a list of
//      rectangles that mustn't overlap.
//

#pragma once
#include <stdint.h>
#include <stdbool.h>

#include "common_module.h"

typedef struct { int16_t x,y,w,h; } BLTRECT;

typedef enum { BLT_MONO,BLT_BOLD,BLT_SANS,BLT_TITLE,BLT_BIG,BLT_SMALL,BLT_FONTS } BLTFONTNAME;

#define BLT_MAX_CLIP        (64)
#define BLT_NO_PAPER        (0xFF000000)                                            // Text on what is there already
#define BLT_MAX_TEXT        (1000)

bool BLTInitialise(void);                                                           // After the display. false : no memory
void BLTSetClip(const BLTRECT *r,int count);                                        // From now on. With 0, nothing can be drawn
void BLTFill(int x,int y,int w,int h,uint32_t rgb);
void BLTBlend(int x,int y,int w,int h,uint32_t rgb,int amount);                     // amount : 0 leaves it as it is, 256 is a fill
void BLTInvert(int x,int y,int w,int h);                                            // Doing it again puts it back
void BLTCopy(int x,int y,int w,int h,int toX,int toY);                              // The two may overlap. Only where it goes to is clipped
void BLTText(int x,int y,int font,const uint8_t *text,int count,uint32_t ink,uint32_t paper);
void BLTLine(int x0,int y0,int x1,int y1,uint32_t rgb);
void BLTPicture(int x,int y,int w,int h,const uint8_t *rgb,int stride);             // Three bytes a pixel : red, green, blue
void BLTFinish(void);                                                               // Wait until it is all drawn
//
//      These two are always on top. They aren't in the queue, and any task may use them.
//
void BLTPointer(int x,int y,bool isShown);
void BLTOutline(int x,int y,int w,int h);                                           // An empty frame, for moving a window. w is 0 for none

int BLTTextWidth(int font,const uint8_t *text,int count);                           // In pixels
int BLTFontHeight(int font);
int BLTFontWidth(int font);                                                         // 0 : each character has its own

// *******************************************************************************************
// *******************************************************************************************
//
//      Name :      main.c
//      Purpose :   Tests the blitter against a slow and simple one, and says how fast it is.
//      Date :      27th December 2026
//      Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
//
// *******************************************************************************************
// *******************************************************************************************
//
//      Random drawing is done by both, while the pointer moves about on top, and then every pixel has to be the
//      same. On the PC it ends with how many are wrong. The board goes round for ever.
//

#include <stdlib.h>
#include <string.h>
#include "lispm.h"
#include "blitter_module_local.h"

#ifdef RUNTIME
#define ROUNDS              (60)
#define IS_FOR_EVER         (false)
#else
#include "esp_heap_caps.h"
#define ROUNDS              (4)
#define IS_FOR_EVER         (true)
#endif
#define COMMANDS            (200)

static uint32_t *model;                                                             // What should be there, $RRGGBB
static BLTRECT clip[BLT_MAX_CLIP];
static int clips = 0;

static int _Random(int n) {
    static uint32_t seed = 12345;
    seed = seed * 1103515245 + 12345;
    return (seed >> 8) % n;
}

static bool _IsClear(int x,int y) {
    if (x < 0 || y < 0 || x >= DSP_WIDTH || y >= DSP_HEIGHT) return false;
    for (int i = 0;i < clips;i++) if (x >= clip[i].x && x < clip[i].x + clip[i].w && y >= clip[i].y && y < clip[i].y + clip[i].h) return true;
    return false;
}

static uint32_t *_Model(int x,int y) { return model + y * DSP_WIDTH + x; }
static void _Set(int x,int y,uint32_t rgb) { if (_IsClear(x,y)) *_Model(x,y) = rgb; }

static uint32_t _Mix(uint32_t a,uint32_t b,int amount,int whole) {                  // From a towards b
    uint32_t r = 0;
    for (int i = 0;i < 24;i += 8) {
        const int p = a >> i & 0xFF,q = b >> i & 0xFF;
        r |= (uint32_t)((whole == 256) ? (p * (256 - amount) + q * amount) >> 8 : p + (q - p) * amount / whole) << i;
    }
    return r;
}

static void _Clip(void) {                                                           // Columns, so that they don't overlap
    int x = _Random(DSP_WIDTH / 2) - 50;
    clips = _Random(4) + (_Random(20) != 0);
    for (int i = 0;i < clips;i++) {
        clip[i] = (BLTRECT){ x,_Random(DSP_HEIGHT) - 50,_Random(DSP_WIDTH / 3) + 1,_Random(DSP_HEIGHT) + 1 };
        x += clip[i].w + _Random(3) * 10;
    }
    BLTSetClip(clip,clips);
}

static void _Command(void) {
    const int x = _Random(DSP_WIDTH + 100) - 100,y = _Random(DSP_HEIGHT + 100) - 100,w = _Random(200),h = _Random(120);
    const uint32_t rgb = _Random(0x1000000),paper = _Random(3) ? (uint32_t)_Random(0x1000000) : BLT_NO_PAPER;
    static uint8_t data[120 * 200 * 3];
    switch (_Random(9)) {
        case 0:
            _Clip();break;
        case 1:
            BLTFill(x,y,w,h,rgb);
            for (int j = 0;j < h;j++) for (int i = 0;i < w;i++) _Set(x + i,y + j,rgb);
            break;
        case 2: {
            const int amount = _Random(257);
            BLTBlend(x,y,w,h,rgb,amount);
            for (int j = 0;j < h;j++) for (int i = 0;i < w;i++) if (_IsClear(x + i,y + j)) _Set(x + i,y + j,_Mix(*_Model(x + i,y + j),rgb,amount,256));
            break;
        }
        case 3:
            BLTInvert(x,y,w,h);
            for (int j = 0;j < h;j++) for (int i = 0;i < w;i++) if (_IsClear(x + i,y + j)) _Set(x + i,y + j,*_Model(x + i,y + j) ^ 0xFFFFFF);
            break;
        case 4: {                                                                   // With one part of clip, as several could spoil each other
            clips = 1;clip[0] = (BLTRECT){ _Random(300),_Random(200),DSP_WIDTH - 400,DSP_HEIGHT - 300 };
            BLTSetClip(clip,1);
            const int dx = _Random(100) - 50,dy = _Random(100) - 50;
            BLTCopy(x,y,w,h,x + dx,y + dy);
            static uint32_t was[120][200];
            for (int j = 0;j < h;j++) for (int i = 0;i < w;i++) was[j][i] = (x + i >= 0 && y + j >= 0 && x + i < DSP_WIDTH && y + j < DSP_HEIGHT) ? *_Model(x + i,y + j) : 0xFFFFFFFF;
            for (int j = 0;j < h;j++) for (int i = 0;i < w;i++) if (was[j][i] != 0xFFFFFFFF) _Set(x + i + dx,y + j + dy,was[j][i]);
            break;
        }
        case 5: case 6: {
            uint8_t text[60];
            const int n = _Random(60),font = _Random(BLT_FONTS);
            const BLTFONT *f = &bltFonts[font];
            int left = x;
            for (int i = 0;i < n;i++) text[i] = _Random(256);
            BLTText(x,y,font,text,n,rgb,paper);
            for (int k = 0;k < n;left += f->widths[text[k++]]) for (int j = 0;j < f->height;j++) for (int i = 0;i < f->widths[text[k]];i++) {
                const int width = f->widths[text[k]],byte = f->data[f->where[text[k]] + j * ((width + 1) / 2) + i / 2];
                if (_IsClear(left + i,y + j)) _Set(left + i,y + j,_Mix((paper == BLT_NO_PAPER) ? *_Model(left + i,y + j) : paper,rgb,(i & 1) ? byte & 15 : byte >> 4,15));
            }
            break;
        }
        case 7: {
            const int x1 = x + _Random(300) - 150,y1 = y + _Random(300) - 150;
            BLTLine(x,y,x1,y1,rgb);
            const int dx = abs(x1 - x),dy = -abs(y1 - y),sx = (x < x1) ? 1 : -1,sy = (y < y1) ? 1 : -1;
            int e = dx + dy,i = x,j = y;
            while (true) {
                _Set(i,j,rgb);
                if (i == x1 && j == y1) break;
                const int twice = 2 * e;
                if (twice >= dy) { e += dy;i += sx; }
                if (twice <= dx) { e += dx;j += sy; }
            }
            break;
        }
        case 8:
            for (int i = 0;i < w * h * 3;i++) data[i] = _Random(256);
            BLTPicture(x,y,w,h,data,w * 3);
            for (int j = 0;j < h;j++) for (int i = 0;i < w;i++) { const uint8_t *p = data + (j * w + i) * 3;_Set(x + i,y + j,p[0] << 16 | p[1] << 8 | p[2]); }
            break;
    }
}

static int _Wrong(int round) {
    int wrong = 0;
    BLTPointer(0,0,false);BLTOutline(0,0,0,0);
    BLTFinish();
    for (int y = 0;y < DSP_HEIGHT;y++) for (int x = 0;x < DSP_WIDTH;x++) {
        if (DSPGetPixel(x,y) == *_Model(x,y)) continue;
        if (wrong++ == 0) LOG("Round %d : %d,%d is %06X and should be %06X",round,x,y,(unsigned)DSPGetPixel(x,y),(unsigned)*_Model(x,y));
    }
    return wrong;
}

static void _Time(const char *what,int n,int bytes,void (*f)(void)) {
    const uint64_t from = COMClockMicroseconds();
    for (int i = 0;i < n;i++) f();
    BLTFinish();
    const uint32_t us = COMClockMicroseconds() - from;
    LOG("%-28s %6d us each, %4d MB/s",what,(int)(us / n),(int)((uint64_t)bytes * n / (us + 1)));
}

static void _AllFill(void) { BLTFill(0,0,DSP_WIDTH,DSP_HEIGHT,0x203040); }
static void _SmallFill(void) { BLTFill(100,100,20,20,0x804020); }
static void _Scroll(void) { BLTCopy(0,18,DSP_WIDTH,DSP_HEIGHT - 18,0,0); }
static void _Text(void) {
    static const char text[] = "(defun factorial (n) (if (< n 2) 1 (* n (factorial (- n 1)))))   ; A page of text, for the time that it takes to draw it, all across the display";
    for (int y = 0;y + 18 <= DSP_HEIGHT;y += 18) BLTText(0,y,BLT_MONO,(const uint8_t *)text,142,0x202020,0xFFFFF0);
}

int MAINPROGRAM(void) {
    const BLTRECT all = { 0,0,DSP_WIDTH,DSP_HEIGHT };
    DSPInitialise();
    #ifdef RUNTIME
    model = malloc(DSP_WIDTH * DSP_HEIGHT * 4);
    #else
    model = heap_caps_malloc(DSP_WIDTH * DSP_HEIGHT * 4,MALLOC_CAP_SPIRAM);
    #endif
    if (model == NULL || !BLTInitialise()) { LOG("There isn't the memory");return 1; }
    int wrong = 0,total = 0;
    do {
        clips = 1;clip[0] = all;BLTSetClip(clip,1);
        BLTFill(0,0,DSP_WIDTH,DSP_HEIGHT,0);
        memset(model,0,DSP_WIDTH * DSP_HEIGHT * 4);
        for (int i = 0;i < ROUNDS;i++) {
            for (int j = 0;j < COMMANDS;j++) {
                if (_Random(3) == 0) BLTPointer(_Random(DSP_WIDTH),_Random(DSP_HEIGHT),true);
                if (_Random(20) == 0) BLTOutline(_Random(DSP_WIDTH) - 50,_Random(DSP_HEIGHT) - 50,_Random(3) * 150,_Random(200) + 1);
                _Command();
            }
            wrong += _Wrong(i) != 0;
        }
        LOG("Blitter : %d commands, %d of %d rounds wrong",ROUNDS * COMMANDS,wrong,ROUNDS);
        total += wrong;wrong = 0;
        BLTSetClip(&all,1);
        _Time("Fill the display",10,DSP_STRIDE * DSP_HEIGHT,_AllFill);
        _Time("Fill 20 x 20",1000,20 * 20 * DSP_BYTES_PER_PIXEL,_SmallFill);
        _Time("Scroll the display",10,DSP_STRIDE * DSP_HEIGHT,_Scroll);
        _Time("A page of text",10,DSP_STRIDE * DSP_HEIGHT,_Text);
        #ifndef RUNTIME
        COMWait(5000);
        #endif
        COMUpdate();
    } while (COMAppRunning() && IS_FOR_EVER);
    return total != 0;
}

// *******************************************************************************************
// *******************************************************************************************
//
//      Name :      blitter.c
//      Purpose :   Drawing on the display : fill, copy, text, lines, pictures, and the pointer.
//      Date :      27th December 2026
//      Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
//
// *******************************************************************************************
// *******************************************************************************************
//
//      The queue is words. A command is a word with what it is (the top 8 bits) and how many words follow, and
//      then those. It never goes over the end of the queue : there is a SKIP there if it would.
//
//      The pointer and the outline are put on last, and taken off before anything is drawn under them.
//

#include <string.h>
#include <stdlib.h>
#include "display_module.h"
#include "blitter_module_local.h"

#ifndef RUNTIME
#include "esp_attr.h"
#include "esp_heap_caps.h"
#include "esp_cache.h"
#endif

typedef enum { SKIP,CLIP,FILL,BLEND,INVERT,COPY,TEXT,LINE,PICTURE } COMMAND;

#define QUEUE               (1 << 15)                                               // Words
#define PIXEL               (DSP_BYTES_PER_PIXEL)
#define MAX_WORDS           (1500)                                                  // The longest command

static uint32_t *queue = NULL;
static volatile uint32_t in = 0,out = 0;                                            // Words ever, so in - out is how full it is
static volatile bool isBusy = false;
static bool hasWorker = false;
static BLTRECT clip[BLT_MAX_CLIP];
static int clips = 0;

static uint8_t *_At(int x,int y) { return DSPGetFrameBuffer() + y * DSP_STRIDE + x * PIXEL; }
static inline void _Put(uint8_t *p,uint32_t rgb) { p[0] = rgb;p[1] = rgb >> 8;p[2] = rgb >> 16; }

/**
 * @brief      What is in both rectangles
 *
 * @return     false if nothing is
 */
static bool _Both(const BLTRECT *a,const BLTRECT *b,BLTRECT *r) {
    const int left = (a->x > b->x) ? a->x : b->x,top = (a->y > b->y) ? a->y : b->y;
    const int right = (a->x + a->w < b->x + b->w) ? a->x + a->w : b->x + b->w;
    const int bottom = (a->y + a->h < b->y + b->h) ? a->y + a->h : b->y + b->h;
    *r = (BLTRECT){ left,top,right - left,bottom - top };
    return r->w > 0 && r->h > 0;
}

/**
 * @brief      Do something to every part of a rectangle that is in the clip. r is the part.
 */
#define EACH_PART(rect,r)   for (int part = 0;part < clips;part++) if (_Both(&clip[part],&(rect),&(r)))

/**
 * @brief      Make part of the display show what has been written. On the board that is only in the cache.
 */
static void _Show(const BLTRECT *r) {
    #ifndef RUNTIME
    if (r->w * 2 > DSP_WIDTH) { DSPFlush(r->y,r->h);return; }
    for (int y = r->y;y < r->y + r->h;y++) {
        esp_cache_msync(_At(r->x,y),r->w * PIXEL,ESP_CACHE_MSYNC_FLAG_DIR_C2M | ESP_CACHE_MSYNC_FLAG_UNALIGNED);
    }
    #endif
}

// *******************************************************************************************
//
//                                      What is always on top
//
// *******************************************************************************************

#define POINTER_WIDTH       (12)
#define POINTER_HEIGHT      (19)

static const char arrow[POINTER_HEIGHT][POINTER_WIDTH + 1] = {                      // # is black, and o white
    "#           ","##          ","#o#         ","#oo#        ","#ooo#       ","#oooo#      ","#ooooo#     ",
    "#oooooo#    ","#ooooooo#   ","#oooooooo#  ","#ooooooooo# ","#oooooo#####","#ooo#oo#    ","#oo##oo#    ",
    "#o#  #oo#   ","##   #oo#   ","#     #oo#  ","      #oo#  ","       ##   " };

static volatile uint32_t pointerAt = 0;                                             // x, y << 16. All in one, as another task sets it
static volatile bool pointerWanted = false;
static BLTRECT pointer = { 0 };                                                     // Where it is shown. w is 0 if it isn't
static uint8_t under[POINTER_HEIGHT][POINTER_WIDTH * PIXEL];
static BLTRECT wantedOutline = { 0 },outline = { 0 };
static volatile uint32_t outlineChange = 0;                                         // Odd while it is being changed

static void _HidePointer(void) {
    if (pointer.w == 0) return;
    for (int y = 0;y < pointer.h;y++) memcpy(_At(pointer.x,pointer.y + y),under[y],pointer.w * PIXEL);
    _Show(&pointer);
    pointer.w = 0;
}

static void _ShowPointer(void) {
    const uint32_t at = pointerAt;
    const BLTRECT all = { 0,0,DSP_WIDTH,DSP_HEIGHT },r = { at & 0xFFFF,at >> 16,POINTER_WIDTH,POINTER_HEIGHT };
    if (!pointerWanted || !_Both(&all,&r,&pointer)) { pointer.w = 0;return; }
    for (int y = 0;y < pointer.h;y++) {
        uint8_t *p = _At(pointer.x,pointer.y + y);
        memcpy(under[y],p,pointer.w * PIXEL);
        for (int x = 0;x < pointer.w;x++,p += PIXEL) {
            if (arrow[y][x] != ' ') _Put(p,(arrow[y][x] == '#') ? 0x000000 : 0xFFFFFF);
        }
    }
    _Show(&pointer);
}

static void _InvertPart(const BLTRECT *r) {
    for (int y = r->y;y < r->y + r->h;y++) {
        uint8_t *p = _At(r->x,y);
        for (int i = 0;i < r->w * PIXEL;i++) p[i] ^= 0xFF;
    }
    _Show(r);
}

static void _InvertOutline(void) {
    const BLTRECT all = { 0,0,DSP_WIDTH,DSP_HEIGHT };
    const BLTRECT o = outline,sides[4] = { { o.x,o.y,o.w,2 },{ o.x,o.y + o.h - 2,o.w,2 },{ o.x,o.y + 2,2,o.h - 4 },{ o.x + o.w - 2,o.y + 2,2,o.h - 4 } };
    BLTRECT r;
    for (int i = 0;i < 4;i++) if (_Both(&all,&sides[i],&r)) _InvertPart(&r);
}

static void _HideOutline(void) { if (outline.w != 0) { _InvertOutline();outline.w = 0; } }

/**
 * @brief      Take off whatever is on top of a rectangle that is going to be drawn in
 */
static void _Uncover(const BLTRECT *r) {
    BLTRECT ignored;
    const bool isUnderOutline = outline.w != 0 && _Both(r,&outline,&ignored);
    if (pointer.w != 0 && (isUnderOutline || _Both(r,&pointer,&ignored))) _HidePointer();
    if (isUnderOutline) _HideOutline();
}

/**
 * @brief      Put back what is on top, where it should be now
 */
static void _Cover(void) {
    const uint32_t change = outlineChange;
    BLTRECT o = wantedOutline;
    if ((change & 1) != 0 || change != outlineChange) o = outline;                  // The next time will do
    if (memcmp(&o,&outline,sizeof(o)) != 0 && (o.w != 0 || outline.w != 0)) {
        _HidePointer();_HideOutline();
        outline = o;
        if (outline.w != 0) _InvertOutline();
    }
    const uint32_t at = pointerAt;
    if (pointer.w != 0 && pointerWanted && pointer.x == (int)(at & 0xFFFF) && pointer.y == (int)(at >> 16)) return;
    _HidePointer();
    _ShowPointer();
}

// *******************************************************************************************
//
//                                          Drawing
//
// *******************************************************************************************

static uint8_t *line = NULL;                                                        // One of the display's, in fast memory

/**
 * @brief      Fill a part. A line is made in fast memory, and copied to each.
 */
static void _FillPart(const BLTRECT *r,uint32_t rgb) {
    for (int i = 0;i < r->w;i++) _Put(line + i * PIXEL,rgb);
    for (int y = r->y;y < r->y + r->h;y++) memcpy(_At(r->x,y),line,r->w * PIXEL);
    _Show(r);
}

static void _BlendPart(const BLTRECT *r,uint32_t rgb,int amount) {
    const int blue = (rgb & 0xFF) * amount,green = (rgb >> 8 & 0xFF) * amount,red = (rgb >> 16 & 0xFF) * amount,rest = 256 - amount;
    for (int y = r->y;y < r->y + r->h;y++) {
        uint8_t *p = _At(r->x,y);
        for (int i = 0;i < r->w;i++,p += PIXEL) {
            p[0] = (p[0] * rest + blue) >> 8;p[1] = (p[1] * rest + green) >> 8;p[2] = (p[2] * rest + red) >> 8;
        }
    }
    _Show(r);
}

/**
 * @brief      Copy to a part from the same place moved by (dx,dy), in the order that doesn't spoil what is still to go
 */
static void _CopyPart(const BLTRECT *r,int dx,int dy) {
    for (int i = 0;i < r->h;i++) {
        const int y = (dy > 0) ? r->y + r->h - 1 - i : r->y + i;
        memmove(_At(r->x,y),_At(r->x - dx,y - dy),r->w * PIXEL);
    }
    _Show(r);
}

//
//      For text with paper : the two pixels of every byte of a mask, in the last colours that were used.
//
static uint8_t (*pairs)[2 * PIXEL] = NULL;
static uint32_t pairsInk = 0,pairsPaper = BLT_NO_PAPER;                             // (That has none, so they will be made)

static uint32_t _Shade(uint32_t ink,uint32_t paper,int shade) {
    uint32_t r = 0;
    for (int i = 0;i < 24;i += 8) {
        const int a = ink >> i & 0xFF,b = paper >> i & 0xFF;
        r |= (uint32_t)(b + (a - b) * shade / 15) << i;
    }
    return r;
}

static void _MakePairs(uint32_t ink,uint32_t paper) {
    uint32_t shades[16];
    if (ink == pairsInk && paper == pairsPaper) return;
    pairsInk = ink;pairsPaper = paper;
    for (int i = 0;i < 16;i++) shades[i] = _Shade(ink,paper,i);
    for (int i = 0;i < 256;i++) { _Put(pairs[i],shades[i >> 4]);_Put(pairs[i] + PIXEL,shades[i & 15]); }
}

/**
 * @brief      One line of a character with paper, from its pixel first to the one before last
 */
static inline uint8_t *_MaskLine(uint8_t *p,const uint8_t *mask,int first,int last) {
    mask += first / 2;
    if ((first & 1) != 0 && first < last) { memcpy(p,pairs[*mask++] + PIXEL,PIXEL);p += PIXEL;first++; }
    for (;first + 1 < last;first += 2,p += 2 * PIXEL) {
        const uint8_t *s = pairs[*mask++];
        p[0] = s[0];p[1] = s[1];p[2] = s[2];p[3] = s[3];p[4] = s[4];p[5] = s[5];
    }
    if (first < last) { memcpy(p,pairs[*mask],PIXEL);p += PIXEL; }
    return p;
}

/**
 * @brief      A part of some text. Each line of it is made in fast memory if it has paper.
 */
static void _TextPart(const BLTRECT *r,int left,int top,const BLTFONT *f,const uint8_t *text,int count,uint32_t ink,uint32_t paper) {
    const bool hasPaper = paper != BLT_NO_PAPER;
    const int right = r->x + r->w;
    if (hasPaper) _MakePairs(ink,paper);
    while (count > 0 && left + f->widths[*text] <= r->x) { left += f->widths[*text++];count--; }
    for (int y = r->y;y < r->y + r->h;y++) {
        uint8_t *p = hasPaper ? line : _At(r->x,y);
        for (int i = 0,x = left;i < count && x < right;i++) {
            const int width = f->widths[text[i]];
            const uint8_t *mask = f->data + f->where[text[i]] + (y - top) * ((width + 1) / 2);
            const int first = (x < r->x) ? r->x - x : 0,last = (x + width > right) ? right - x : width;
            x += width;
            if (hasPaper) { p = _MaskLine(p,mask,first,last);continue; }
            for (int j = first;j < last;j++,p += PIXEL) {
                const int shade = (j & 1) ? mask[j / 2] & 15 : mask[j / 2] >> 4;
                if (shade != 0) for (int k = 0;k < PIXEL;k++) p[k] += ((int)(ink >> (8 * k) & 0xFF) - p[k]) * shade / 15;
            }
        }
        if (hasPaper) memcpy(_At(r->x,y),line,r->w * PIXEL);
    }
    _Show(r);
}

/**
 * @brief      The points of a line that are in a part. All of them are gone through, so they are the same in every part.
 */
static void _LinePart(const BLTRECT *r,int x0,int y0,int x1,int y1,uint32_t rgb) {
    const int dx = abs(x1 - x0),dy = -abs(y1 - y0),sx = (x0 < x1) ? 1 : -1,sy = (y0 < y1) ? 1 : -1;
    int error = dx + dy;
    while (true) {
        if (x0 >= r->x && x0 < r->x + r->w && y0 >= r->y && y0 < r->y + r->h) _Put(_At(x0,y0),rgb);
        if (x0 == x1 && y0 == y1) break;
        const int twice = 2 * error;
        if (twice >= dy) { error += dy;x0 += sx; }
        if (twice <= dx) { error += dx;y0 += sy; }
    }
    _Show(r);
}

static int _Int(uint32_t w) { return (int32_t)w; }

/**
 * @brief      Do one command. w is what comes after its first word.
 */
static void _Do(COMMAND command,const uint32_t *w,int words) {
    BLTRECT r,all = { 0 };
    if (command == CLIP) { clips = words / 2;memcpy(clip,w,words * 4);return; }
    if (command == SKIP) return;
    all = (BLTRECT){ _Int(w[0]),_Int(w[1]),_Int(w[2]),_Int(w[3]) };
    EACH_PART(all,r) {
        _Uncover(&r);
        switch (command) {
            case FILL:      _FillPart(&r,w[4]);break;
            case BLEND:     _BlendPart(&r,w[4],w[5]);break;
            case INVERT:    _InvertPart(&r);break;
            case TEXT:      _TextPart(&r,all.x,all.y,&bltFonts[w[6]],(const uint8_t *)(w + 8),w[7],w[4],w[5]);break;
            case LINE:      _LinePart(&r,_Int(w[4]),_Int(w[5]),_Int(w[6]),_Int(w[7]),w[8]);break;
            case PICTURE:   memcpy(_At(r.x,r.y),(const uint8_t *)(w + 4) + (r.x - all.x) * PIXEL,r.w * PIXEL);_Show(&r);break;
            case COPY: {
                const BLTRECT from = { r.x - _Int(w[4]),r.y - _Int(w[5]),r.w,r.h };
                _Uncover(&from);
                _CopyPart(&r,_Int(w[4]),_Int(w[5]));
                break;
            }
            default:        break;
        }
    }
}

/**
 * @brief      Everything in the queue. On the board this is run by core 1's worker each time that it is woken.
 */
static void _Work(void) {
    isBusy = true;
    __sync_synchronize();
    while (out != in) {
        __sync_synchronize();
        const uint32_t *w = queue + out % QUEUE;
        const int words = w[0] & 0xFFFFFF;
        _Do(w[0] >> 24,w + 1,words);
        __sync_synchronize();
        out += words + 1;
    }
    _Cover();
    __sync_synchronize();
    isBusy = false;
}

static void _Wake(void) { if (hasWorker) COMWakeWorker(); else _Work(); }

// *******************************************************************************************
//
//                                          The queue
//
// *******************************************************************************************

static bool _HasRoom(uint32_t words) { return QUEUE - (in - out) >= words; }

/**
 * @brief      Get room for a command. The words after its first are for the caller to fill in, and then _Give() it.
 */
static uint32_t *_Take(int words) {
    const uint32_t left = QUEUE - in % QUEUE,wanted = words + 1;
    while (!_HasRoom(wanted + (left < wanted ? left : 0))) { _Wake();COMWait(1); }
    if (left < wanted) {
        queue[in % QUEUE] = SKIP << 24 | (left - 1);
        __sync_synchronize();
        in += left;
    }
    return queue + in % QUEUE + 1;
}

static void _Give(COMMAND command,int words) {
    queue[in % QUEUE] = (uint32_t)command << 24 | words;
    __sync_synchronize();
    in += words + 1;
    _Wake();
}

static uint32_t *_TakeRect(int words,int x,int y,int w,int h) {
    uint32_t *q = _Take(words);
    q[0] = x;q[1] = y;q[2] = w;q[3] = h;
    return q;
}

/**
 * @brief      Is it empty, or too far off the display for a BLTRECT ?
 */
static bool _IsNothing(int x,int y,int w,int h) {
    return w <= 0 || h <= 0 || x >= DSP_WIDTH || y >= DSP_HEIGHT || x + w <= 0 || y + h <= 0 || w > 30000 || h > 30000 || queue == NULL;
}

void BLTSetClip(const BLTRECT *r,int count) {
    const BLTRECT all = { 0,0,DSP_WIDTH,DSP_HEIGHT };
    BLTRECT parts[BLT_MAX_CLIP];
    int n = 0;
    for (int i = 0;i < count && n < BLT_MAX_CLIP;i++) if (_Both(&all,&r[i],&parts[n])) n++;
    if (queue == NULL) return;
    memcpy(_Take(n * 2),parts,n * sizeof(BLTRECT));
    _Give(CLIP,n * 2);
}

void BLTFill(int x,int y,int w,int h,uint32_t rgb) {
    if (_IsNothing(x,y,w,h)) return;
    _TakeRect(5,x,y,w,h)[4] = rgb;
    _Give(FILL,5);
}

void BLTBlend(int x,int y,int w,int h,uint32_t rgb,int amount) {
    if (_IsNothing(x,y,w,h) || amount <= 0) return;
    uint32_t *q = _TakeRect(6,x,y,w,h);
    q[4] = rgb;q[5] = (amount > 256) ? 256 : amount;
    _Give(BLEND,6);
}

void BLTInvert(int x,int y,int w,int h) {
    if (_IsNothing(x,y,w,h)) return;
    _TakeRect(4,x,y,w,h);
    _Give(INVERT,4);
}

/**
 * @brief      Copy one part of the display to another. What would come from outside the display isn't copied.
 */
void BLTCopy(int x,int y,int w,int h,int toX,int toY) {
    const int dx = toX - x,dy = toY - y;
    if (x < 0) { w += x;x = 0; }
    if (y < 0) { h += y;y = 0; }
    if (x + w > DSP_WIDTH) w = DSP_WIDTH - x;
    if (y + h > DSP_HEIGHT) h = DSP_HEIGHT - y;
    if (_IsNothing(x + dx,y + dy,w,h)) return;
    uint32_t *q = _TakeRect(6,x + dx,y + dy,w,h);
    q[4] = dx;q[5] = dy;
    _Give(COPY,6);
}

void BLTText(int x,int y,int font,const uint8_t *text,int count,uint32_t ink,uint32_t paper) {
    if (font < 0 || font >= BLT_FONTS) return;
    while (count > 0) {
        const int n = (count > BLT_MAX_TEXT) ? BLT_MAX_TEXT : count,w = BLTTextWidth(font,text,n);
        if (!_IsNothing(x,y,w,bltFonts[font].height)) {
            const int words = 8 + (n + 3) / 4;
            uint32_t *q = _TakeRect(words,x,y,w,bltFonts[font].height);
            q[4] = ink;q[5] = paper;q[6] = font;q[7] = n;
            memcpy(q + 8,text,n);
            _Give(TEXT,words);
        }
        x += w;text += n;count -= n;
    }
}

void BLTLine(int x0,int y0,int x1,int y1,uint32_t rgb) {
    const int x = (x0 < x1) ? x0 : x1,y = (y0 < y1) ? y0 : y1;
    if (_IsNothing(x,y,abs(x1 - x0) + 1,abs(y1 - y0) + 1)) return;
    uint32_t *q = _TakeRect(9,x,y,abs(x1 - x0) + 1,abs(y1 - y0) + 1);
    q[4] = x0;q[5] = y0;q[6] = x1;q[7] = y1;q[8] = rgb;
    _Give(LINE,9);
}

/**
 * @brief      Each line of a picture is a command, or more if it is too long for one
 */
void BLTPicture(int x,int y,int w,int h,const uint8_t *rgb,int stride) {
    const int most = (MAX_WORDS - 8) * 4 / PIXEL;
    for (int j = 0;j < h;j++) for (int i = 0;i < w;i += most) {
        const int n = (w - i > most) ? most : w - i,words = 4 + (n * PIXEL + 3) / 4;
        if (_IsNothing(x + i,y + j,n,1)) continue;
        uint8_t *to = (uint8_t *)(_TakeRect(words,x + i,y + j,n,1) + 4);
        const uint8_t *from = rgb + j * stride + i * 3;
        for (int k = 0;k < n;k++,to += PIXEL,from += 3) { to[0] = from[2];to[1] = from[1];to[2] = from[0]; }
        _Give(PICTURE,words);
    }
}

void BLTFinish(void) {
    if (!hasWorker) return;
    _Wake();
    while (out != in || isBusy) COMWait(1);
}

void BLTPointer(int x,int y,bool isShown) {
    const uint32_t at = (x & 0xFFFF) | (uint32_t)y << 16;
    if (queue == NULL || (at == pointerAt && isShown == pointerWanted)) return;
    pointerAt = at;pointerWanted = isShown;
    _Wake();
}

void BLTOutline(int x,int y,int w,int h) {
    if (queue == NULL) return;
    outlineChange++;
    __sync_synchronize();
    wantedOutline = (w <= 0) ? (BLTRECT){ 0 } : (BLTRECT){ x,y,(w < 4) ? 4 : w,(h < 4) ? 4 : h };
    __sync_synchronize();
    outlineChange++;
    _Wake();
}

int BLTTextWidth(int font,const uint8_t *text,int count) {
    int w = 0;
    if (font < 0 || font >= BLT_FONTS) return 0;
    for (int i = 0;i < count;i++) w += bltFonts[font].widths[text[i]];
    return w;
}

int BLTFontHeight(int font) { return (font < 0 || font >= BLT_FONTS) ? 0 : bltFonts[font].height; }
int BLTFontWidth(int font) { return (font < 0 || font >= BLT_FONTS) ? 0 : bltFonts[font].width; }

bool BLTInitialise(void) {
    if (queue != NULL) return true;
    #ifdef RUNTIME
    line = malloc(DSP_STRIDE);pairs = malloc(256 * 2 * PIXEL);
    uint32_t *q = malloc(QUEUE * 4);
    #else
    line = heap_caps_malloc(DSP_STRIDE,MALLOC_CAP_INTERNAL | MALLOC_CAP_8BIT);
    pairs = heap_caps_malloc(256 * 2 * PIXEL,MALLOC_CAP_INTERNAL | MALLOC_CAP_8BIT);
    uint32_t *q = heap_caps_malloc(QUEUE * 4,MALLOC_CAP_SPIRAM);
    #endif
    if (line == NULL || pairs == NULL || q == NULL) return false;
    queue = q;
    #ifndef RUNTIME
    hasWorker = COMStartWorker(_Work);
    #endif
    return true;
}

// *******************************************************************************************
// *******************************************************************************************
//
//      Name :      console.c
//      Purpose :   A plain text screen, for Lisp until it has windows, and for when they are broken.
//      Date :      27th December 2026
//      Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
//
// *******************************************************************************************
// *******************************************************************************************
//
//      Lisp's task puts characters in one queue, and takes them from another. Everything else is done by
//      CONUpdate(), in the main loop.
//

#include "lispm.h"
#include <string.h>
#include "kernel_module.h"
#include "console.h"

#ifdef RUNTIME
#define IN_PSRAM
#else
#include "esp_attr.h"
#define IN_PSRAM            EXT_RAM_BSS_ATTR                                        // Not in internal RAM
#endif

#define MARGIN              (8)
#define PAPER               (0x102030)
#define INK                 (0xE0E0E0)
#define CURSOR              (0xF0A030)
#define MAX_ROWS            (140)
#define MAX_COLUMNS         (256)
#define QUEUE               (4096)

typedef struct { volatile uint32_t in,out;uint8_t data[QUEUE]; } CHARACTERS;
IN_PSRAM static CHARACTERS toScreen,fromUser,keys;

IN_PSRAM static char text[MAX_ROWS][MAX_COLUMNS + 1];
static bool isChanged[MAX_ROWS];
static int rows,columns,row = 0,column = 0;
static int across,down;                                                             // A character's size
static IN_PSRAM char line[1000];                                                    // What is being typed
static int length = 0;
static volatile bool isWaiting = false;                                             // Lisp has asked for a character, and there are none

static bool _Put(CHARACTERS *q,int c) {
    if (q->in - q->out == QUEUE) return false;
    q->data[q->in % QUEUE] = c;
    __sync_synchronize();
    q->in++;
    return true;
}

static int _Take(CHARACTERS *q) {
    if (q->in == q->out) return KER_NOTHING;
    const int c = q->data[q->out % QUEUE];
    __sync_synchronize();
    q->out++;
    return c;
}

static void _NewLine(void) {
    column = 0;
    if (++row < rows) return;
    row = rows - 1;
    memmove(text[0],text[1],(rows - 1) * sizeof(text[0]));
    memset(text[row],' ',columns);
    memset(isChanged,true,sizeof(isChanged));
}

static void _Show(int c) {
    isChanged[row] = true;
    if (c == '\n') { _NewLine();return; }
    if (column == columns) _NewLine();
    text[row][column++] = (c < 32) ? '?' : c;
    isChanged[row] = true;
}

static void _RubOut(void) {
    isChanged[row] = true;
    if (column == 0 && row > 0) { row--;column = columns; }
    if (column > 0) text[row][--column] = ' ';
    isChanged[row] = true;
}

static void _Empty(void) { for (int c = _Take(&toScreen);c != KER_NOTHING;c = _Take(&toScreen)) _Show(c); }

static void _Write(int c) {
    while (!_Put(&toScreen,c)) {
        #ifdef RUNTIME
        _Empty();                                                                   // (It is the same thread)
        #else
        COMWait(1);
        #endif
    }
}

static int _Read(void) {
    const int c = _Take(&fromUser);
    if (c == KER_NOTHING) isWaiting = true;
    return c;
}

void CONInitialise(void) {
    if (!BLTInitialise()) ERROR("There is no memory for the blitter");
    across = BLTFontWidth(BLT_MONO);down = BLTFontHeight(BLT_MONO);
    columns = (DSP_WIDTH - 2 * MARGIN) / across;rows = (DSP_HEIGHT - 2 * MARGIN) / down;
    if (columns > MAX_COLUMNS) columns = MAX_COLUMNS;
    if (rows > MAX_ROWS) rows = MAX_ROWS;
    for (int i = 0;i < rows;i++) { memset(text[i],' ',columns);text[i][columns] = '\0'; }
    CONShow();
    KERSetText(_Write,_Read);
}

void CONShow(void) {
    const BLTRECT all = { 0,0,DSP_WIDTH,DSP_HEIGHT };
    BLTSetClip(&all,1);
    BLTFill(0,0,DSP_WIDTH,DSP_HEIGHT,PAPER);
    memset(isChanged,true,sizeof(isChanged));
}

void CONEmpty(void) { _Empty(); }

void CONWrite(const char *s) { while (*s != '\0') _Show(*s++); }

/**
 * @brief      A key. A line goes to Lisp when it is finished.
 */
static void _Key(int key) {
    if (key == KBD_BACKSPACE) {
        if (length > 0) { length--;_RubOut(); }
    } else if (key == KBD_RETURN) {
        for (int i = 0;i < length;i++) _Put(&fromUser,line[i]);
        isWaiting = false;                                                          // (Before Lisp can see the end of it)
        _Put(&fromUser,'\n');
        length = 0;_NewLine();
    } else if (key >= 32 && key < 127 && length < (int)sizeof(line)) {
        line[length++] = key;_Show(key);
    }
}

void CONTyped(uint8_t c) { _Put(&keys,(c == '\n') ? KBD_RETURN : c); }           // From control.py

void CONUpdate(void) {
    static int lastRow = -1;
    _Empty();
    while (KBDIsKeyAvailable()) _Put(&keys,KBDGetKey());
    while (isWaiting && toScreen.in == toScreen.out && keys.in != keys.out) _Key(_Take(&keys)); // Not in the middle of an answer
    if (lastRow >= 0 && lastRow != row) isChanged[lastRow] = true;
    for (int i = 0;i < rows;i++) {
        if (!isChanged[i]) continue;
        const int y = MARGIN + i * down;
        isChanged[i] = false;
        BLTText(MARGIN,y,BLT_MONO,(const uint8_t *)text[i],columns,INK,PAPER);
        if (i == row && column < columns) BLTFill(MARGIN + column * across,y + down - 3,across,3,CURSOR);
    }
    lastRow = row;
}

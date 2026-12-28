// *******************************************************************************************
// *******************************************************************************************
//
//      Name :      devices.c
//      Purpose :   What Lisp can do to the machine : %service 26, and (%device operation ...).
//      Date :      27th December 2026
//      Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
//
// *******************************************************************************************
// *******************************************************************************************
//
//      _Device() is called by Lisp's task, with numbers, which it can change, and perhaps a string. Everything
//      else is the main loop's. The events go from one to the other in a queue.
//
//      runtime/graphics.lisp and runtime/windows.lisp have the same numbers for the operations and events.
//

#include "lispm.h"
#include <string.h>
#include <stdlib.h>
#include "kernel_module.h"
#include "usb_keycodes.h"
#include "network_module.h"
#include "sound_module.h"
#include "synth_module.h"
#include <time.h>
#include "console.h"
#include "devices.h"

typedef enum {
    DISPLAY = 1,WINDOWS,CLIP,FILL,BLEND,INVERT,COPY,TEXT,LINE,PICTURE,FINISH,OUTLINE,FONT,TEXT_WIDTH,EVENT,POINTER,
    NETWORK,ASK,IS_DONE,TAKE,CLOCK,
    NOTE,SOUND_DATA,SILENCE,SOUND_STATE,VOLUME,
    SERIAL,SERIAL_SEND,SERIAL_READ,I2C,SPI,PIN,ZONE
} OPERATION;

typedef enum { NONE,PRESSED,RELEASED,MOVED,BUTTON_DOWN,BUTTON_UP,WHEEL } EVENTTYPE;
typedef struct { int32_t type,n[3]; } EVENTS;

#define QUEUE               (128)
#define REPEAT_AFTER        (400)                                                   // ms
#define REPEAT_EVERY        (40)
#define LEFT                (1)
#define RIGHT               (2)
#define A_CHARACTER         (256)                                                   // More than any key's code

static EVENTS queue[QUEUE];
static volatile uint32_t in = 0,out = 0;
static volatile bool hasWindows = false,hasMoved = false;
static int mouseX,mouseY,buttons = 0;
static int32_t lastWheel = 0;
static uint8_t repeating = 0,modifiers = 0;                                         // The key that is held
static uint32_t repeatAt = 0;

static void _Put(EVENTTYPE type,int32_t a,int32_t b,int32_t c) {
    if (in - out == QUEUE) return;                                                  // Lisp isn't listening
    queue[in % QUEUE] = (EVENTS){ type,{ a,b,c } };
    __sync_synchronize();
    in++;
}

/**
 * @brief      The next event. Moving the mouse isn't queued, as only where it is now matters.
 *
 * @return     Its type, or NONE
 */
static int32_t _NextEvent(int32_t *n) {
    if (in != out) {
        __sync_synchronize();
        const EVENTS e = queue[out % QUEUE];
        memcpy(n,e.n,sizeof(e.n));
        __sync_synchronize();
        out++;
        return e.type;
    }
    if (!hasMoved) return NONE;
    hasMoved = false;
    n[0] = mouseX;n[1] = mouseY;n[2] = buttons;
    return MOVED;
}

//
//      What control.py types. They are characters, not keys, so it doesn't matter which keyboard has been chosen.
//
#define TYPED               (4096)
static IN_PSRAM uint8_t typed[TYPED];
static uint32_t typedIn = 0,typedOut = 0;

static int _Type(const uint8_t *text,int count) {
    if (typedIn - typedOut + count <= TYPED) for (int i = 0;i < count;i++) typed[typedIn++ % TYPED] = text[i];
    return typedIn - typedOut;
}

static void _TypeSome(void) {
    while (typedOut != typedIn && (!hasWindows || in - out < QUEUE / 2)) {
        const uint8_t c = typed[typedOut++ % TYPED];
        if (hasWindows) _Put(PRESSED,A_CHARACTER + c,0,0); else CONTyped(c);
    }
}

static void _Key(uint8_t code,uint8_t bits,bool isDown) {
    modifiers = bits;
    if (!hasWindows) return;
    _Put(isDown ? PRESSED : RELEASED,code,bits,0);
    if (code >= KEY_LEFTCTRL) return;
    if (isDown) { repeating = code;repeatAt = COMClock() + REPEAT_AFTER; }
    else if (code == repeating) repeating = 0;
}

/**
 * @brief      Follow the mouse. The PC's pointer is where it says. The board's mouse says how far it has moved, and
 *             goes further if it is quick.
 */
static void _Mouse(void) {
    static int32_t lastX = 0,lastY = 0;
    static int lastPointerX = -1,lastPointerY = -1;
    int32_t x = 0,y = 0,b = 0;
    int px,py,toX = mouseX,toY = mouseY;
    HIDGetMouseMovement(&x,&y);
    const int dx = x - lastX,dy = y - lastY;
    lastX = x;lastY = y;
    if (HIDGetPointer(&px,&py) && (px != lastPointerX || py != lastPointerY)) { lastPointerX = toX = px;lastPointerY = toY = py; }
    else if (dx != 0 || dy != 0) {
        #ifdef RUNTIME
        const int by = 1;
        #else
        const int by = (dx * dx + dy * dy > 100) ? 2 : 1;
        #endif
        toX += dx * by;toY += dy * by;
    }
    toX = (toX < 0) ? 0 : (toX >= DSP_WIDTH) ? DSP_WIDTH - 1 : toX;
    toY = (toY < 0) ? 0 : (toY >= DSP_HEIGHT) ? DSP_HEIGHT - 1 : toY;
    if (toX != mouseX || toY != mouseY) {
        mouseX = toX;mouseY = toY;hasMoved = true;
        BLTPointer(mouseX,mouseY,true);
    }
    HIDGetMouseStatus(NULL,NULL,&b);
    const int now = ((b & 1) ? LEFT : 0) | ((b & 4) ? RIGHT : 0);                   // The middle one isn't used
    for (int i = LEFT;i <= RIGHT;i *= 2) {
        if ((now & i) != (buttons & i)) _Put((now & i) ? BUTTON_DOWN : BUTTON_UP,mouseX,mouseY,i);
    }
    buttons = now;
    const int32_t wheel = HIDGetMouseWheel();
    if (wheel != lastWheel) _Put(WHEEL,mouseX,mouseY,wheel - lastWheel);
    lastWheel = wheel;
}

//
//      What has been asked of the network, by number. Lisp asks, looks now and then whether it is done, and takes it.
//
#define REQUESTS            (16)
static NETREQUEST *requests[REQUESTS];

static int32_t _Ask(int32_t action,int32_t connection,const uint8_t *data,int32_t size,uint32_t dataSize) {
    int n = 0;
    while (n < REQUESTS && requests[n] != NULL) n++;
    if (n == REQUESTS || action < NET_OPEN || action > NET_CLOSE || size < 0 || size > 0x100000) return KER_NO_DEVICE;
    if (action == NET_OPEN || action == NET_WRITE) { if (data == NULL) return KER_NO_DEVICE;size = dataSize; }
    if (action == NET_OPEN) {                                                       // It has to end with a 0
        char *name = malloc(size + 1);
        if (name == NULL) return KER_NO_DEVICE;
        memcpy(name,data,size);name[size] = '\0';
        requests[n] = NETAsk(NET_OPEN,0,name,size + 1);
        free(name);
    } else requests[n] = NETAsk((NETACTION)action,connection,(action == NET_WRITE) ? data : NULL,size);
    return (requests[n] == NULL) ? KER_NO_DEVICE : n;
}

/**
 * @brief      The time here, as days since 1970 and seconds since midnight, as Lisp's small numbers can't hold it in one, and
 *             how many seconds ahead of Greenwich's it is
 */
static void _Clock(int32_t *n) {
    const time_t now = time(NULL);
    const struct tm here = *localtime(&now),there = *gmtime(&now);
    int32_t ahead = (here.tm_hour - there.tm_hour) * 3600 + (here.tm_min - there.tm_min) * 60;
    if (here.tm_mday != there.tm_mday) ahead += ((here.tm_year != there.tm_year) ? here.tm_year > there.tm_year : here.tm_yday > there.tm_yday) ? 86400 : -86400;
    const int64_t local = (int64_t)now + ahead;
    n[0] = local / 86400;n[1] = local % 86400;n[2] = ahead;
}

/**
 * @brief      Give the synthesiser a sound. n is its number, bits (8, which has no sign, or 16), channels, samples a second (0 for
 *             a wave), and where in the data it starts and how many bytes there are.
 */
static bool _SoundData(const int32_t *n,const uint8_t *data,uint32_t size) {
    const int bytes = n[1] / 8 * n[2];
    if (data == NULL || (n[1] != 8 && n[1] != 16) || n[2] < 1 || n[2] > 2 || n[3] < 0 || n[4] < 0 || n[5] < bytes || (uint32_t)n[4] > size || (uint32_t)n[5] > size - n[4]) return false;
    const uint32_t count = n[5] / bytes;
    int16_t *samples = malloc(count * sizeof(int16_t));
    if (samples == NULL) return false;
    data += n[4];
    for (uint32_t i = 0;i < count;i++) {
        int sum = 0;
        for (int c = 0;c < n[2];c++,data += n[1] / 8) sum += (n[1] == 8) ? (data[0] - 128) * 256 : (int16_t)(data[0] | data[1] << 8);
        samples[i] = sum / n[2];
    }
    const bool isOkay = SYNSetSound(n[0],samples,count,n[3]);
    free(samples);
    return isOkay;
}

/**
 * @brief      One operation. n is numbers, that can be changed, and data is NULL or a string.
 */
static int32_t _Device(int operation,int32_t *n,int count,uint8_t *data,uint32_t size) {
    static const uint8_t needs[] = { 0,2,1,0,5,6,4,6,7,5,6,0,4,2,3,3,3,0,3,2,1,3,12,6,0,3,1,3,1,0,3,3,2,1 };           // How many numbers each has
    if (operation < DISPLAY || operation > ZONE || count < needs[operation]) return KER_NO_DEVICE;
    switch ((OPERATION)operation) {
        case DISPLAY:
            n[0] = DSP_WIDTH;n[1] = DSP_HEIGHT;return 1;
        case WINDOWS:
            if (n[0] != 0) { in = out = 0;repeating = 0; }
            hasWindows = n[0] != 0;
            BLTPointer(mouseX,mouseY,hasWindows);BLTOutline(0,0,0,0);BLTFinish();
            return 1;
        case CLIP: {
            BLTRECT r[BLT_MAX_CLIP];
            const int rects = (count / 4 > BLT_MAX_CLIP) ? BLT_MAX_CLIP : count / 4;
            for (int i = 0;i < rects;i++) r[i] = (BLTRECT){ n[i * 4],n[i * 4 + 1],n[i * 4 + 2],n[i * 4 + 3] };
            BLTSetClip(r,rects);
            return rects;
        }
        case FILL:          BLTFill(n[0],n[1],n[2],n[3],n[4]);return 1;
        case BLEND:         BLTBlend(n[0],n[1],n[2],n[3],n[4],n[5]);return 1;
        case INVERT:        BLTInvert(n[0],n[1],n[2],n[3]);return 1;
        case COPY:          BLTCopy(n[0],n[1],n[2],n[3],n[4],n[5]);return 1;
        case LINE:          BLTLine(n[0],n[1],n[2],n[3],n[4]);return 1;
        case FINISH:        BLTFinish();return 1;
        case OUTLINE:       BLTOutline(n[0],n[1],n[2],n[3]);return 1;
        case FONT:          { const int f = n[0];n[0] = BLTFontHeight(f);n[1] = BLTFontWidth(f);return 1; }
        case EVENT:         return _NextEvent(n);
        case POINTER:
            mouseX = n[0];mouseY = n[1];
            BLTPointer(mouseX,mouseY,n[2] != 0);
            return 1;
        case TEXT:                                                                  // x y font ink paper from count. paper is -1 for none
        case TEXT_WIDTH: {                                                          // font from count
            const int from = n[count - 2],wanted = n[count - 1],font = (operation == TEXT) ? n[2] : n[0];
            if (data == NULL || from < 0 || wanted < 0 || (uint32_t)from + wanted > size) return KER_NO_DEVICE;
            if (operation == TEXT) BLTText(n[0],n[1],font,data + from,wanted,n[3],(n[4] < 0) ? BLT_NO_PAPER : (uint32_t)n[4]);
            return BLTTextWidth(font,data + from,wanted);
        }
        case PICTURE:                                                               // x y w h stride from
            if (data == NULL || n[2] <= 0 || n[3] <= 0 || n[4] < 0 || n[5] < 0 || (uint64_t)n[5] + (uint64_t)n[4] * (n[3] - 1) + n[2] * 3 > size) return KER_NO_DEVICE;
            BLTPicture(n[0],n[1],n[2],n[3],data + n[5],n[4]);
            return 1;
        case NETWORK: {                                                             // Its state. data gets the address, and spaces
            const char *address = NETGetAddress();
            for (uint32_t i = 0;i < size;i++) data[i] = (i < strlen(address)) ? address[i] : ' ';
            return NETGetState();
        }
        case ASK:           return _Ask(n[0],n[1],data,n[2],size);                  // action connection size, and its number comes back
        case IS_DONE:                                                               // number, and its result goes after it
            if (n[0] < 0 || n[0] >= REQUESTS || requests[n[0]] == NULL) return KER_NO_DEVICE;
            if (!NETIsDone(requests[n[0]])) return 0;
            n[1] = requests[n[0]]->result;
            return 1;
        case TAKE: {                                                                // number. What was read goes in data, if there is any
            if (n[0] < 0 || n[0] >= REQUESTS || requests[n[0]] == NULL) return KER_NO_DEVICE;
            NETREQUEST *r = requests[n[0]];
            if (data != NULL && NETIsDone(r) && r->result > 0) memcpy(data,r->data,((uint32_t)r->result < size) ? (uint32_t)r->result : size);
            requests[n[0]] = NULL;
            NETForget(r);
            return 1;
        }
        case CLOCK:         _Clock(n);return 1;
        case NOTE: {                                                                // SYNNOTE's, in order. 0 is right, 1 too many, and 2 no such sound
            const SYNNOTE note = { .at = (uint32_t)n[0],.sound = n[1],.frequency = n[2],.length = n[3],.volume = n[4],.pan = n[5],
                                   .attack = n[6],.decay = n[7],.sustain = n[8],.release = n[9],.cutoff = n[10],.slide = n[11] };
            return SYNPlay(&note);
        }
        case SOUND_DATA:    return _SoundData(n,data,size) ? 1 : KER_NO_DEVICE;
        case SILENCE:       SYNStop();return 1;
        case SOUND_STATE:   n[0] = SYNGetTime() & 0x3FFFFFFF;n[1] = SYNGetWaiting();n[2] = SYNGetPlaying();return 1;
        case VOLUME:        SNDSetVolume(n[0]);return 1;
        case SERIAL:        return UEXSerial(n[0],n[1],n[2]);                       // baud bits parity
        case SERIAL_SEND: {                                                         // From where. How many could be sent
            int sent = 0;
            if (data == NULL || n[0] < 0) return KER_NO_DEVICE;
            for (uint32_t i = n[0];i < size && COMUartWrite(data[i]);i++) sent++;
            return sent;
        }
        case SERIAL_READ: {                                                         // How many there were, up to data's size
            int byte;
            uint32_t got = 0;
            while (data != NULL && got < size && (byte = COMUartRead()) >= 0) data[got++] = byte;
            return got;
        }
        case I2C:                                                                   // address, and how many to write and read. Both are in data
            if (n[1] < 0 || n[2] < 0 || (uint32_t)n[1] > size || (uint32_t)n[2] > size) return UEX_WRONG;
            return UEXI2C(n[0],data,n[1],data,n[2]);
        case SPI:           return (data == NULL || n[2] < 0 || (uint32_t)n[2] > size) ? UEX_WRONG : UEXSPI(n[0],n[1],data,n[2]);
        case PIN:           { int level = 0;const UEXRESULT r = UEXPin(n[0],(UEXPIN)n[1],&level);n[1] = level;return r; }
        case ZONE:          NETSetZone(n[0]);return 1;
    }
    return KER_NO_DEVICE;
}

void DEVInitialise(void) {
    mouseX = DSP_WIDTH / 2;mouseY = DSP_HEIGHT / 2;
    if (!BLTInitialise()) LOG("There is no memory for the blitter");
    CTLSetTyper(_Type);
    SYNInitialise(SNDGetSampleFrequency());
    SNDSetSource(SYNRender);
    KBDSetKeyHandler(_Key);
    KERSetDevice(_Device);
}

void DEVUpdate(void) {
    _TypeSome();
    if (!hasWindows) return;
    while (KBDIsKeyAvailable()) KBDGetKey();                                        // (They come by way of _Key)
    if (repeating != 0 && COMClock() >= repeatAt) { _Put(PRESSED,repeating,modifiers,1);repeatAt = COMClock() + REPEAT_EVERY; }
    _Mouse();
}

bool DEVHasWindows(void) { return hasWindows; }

void DEVLispHasEnded(void) {
    hasWindows = false;
    BLTPointer(mouseX,mouseY,false);BLTOutline(0,0,0,0);
    BLTFinish();
}

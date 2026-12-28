// *******************************************************************************************
// *******************************************************************************************
//
//      Name :      kernel.c
//      Purpose :   What compiled Lisp stands on : memory, the collector, catch and throw, and starting a world.
//      Date :      27th December 2026
//      Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
//
// *******************************************************************************************
// *******************************************************************************************
//
//      The kernel sees the processor's registers as an array. On the PC it is that of the RISC-V
//      processor in software. On the board it is where they were put when compiled code called here.
//

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <time.h>
#include <math.h>
#include <dirent.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <setjmp.h>
#include "common_module.h"
#include "kernel_module.h"
#include "riscv_module.h"

enum { RA = 1,SP = 2,T0 = 5,T1 = 6,T2 = 7,S0 = 8,S1 = 9,A0 = 10,A1 = 11,A2 = 12,A3 = 13,A4 = 14,A5 = 15,A7 = 17,S2 = 18,S3 = 19,S4 = 20,S5 = 21 };
static uint32_t *x;                                                                 // The registers
static uint32_t *pc;                                                                // Where to go on from. Set it to go somewhere else

// *******************************************************************************************
//
//                                          Memory
//
// *******************************************************************************************

static uint32_t newBase,threadBase,stackBase,cardsBase;                             // Their addresses. The world's are always the same, but not these
static uint32_t stackTop;                                                           // Where Lisp's part of the stack started

#define CARD_BITS           (10)
#define CARDS               (1 << (24 - CARD_BITS))                                 // For 16MB, whatever KER_HALF is : compiled code marks one for any address, new or old
#define NO_START            (0xFFFF)
#define FORWARD             (31u << 3 | 6)

typedef enum { T_SYMBOL,T_FUNCTION,T_VECTOR,T_STRING,T_BYTES,T_WORDS,T_BIGNUM,T_FLOAT,T_STRUCTURE,T_ARRAY } TYPE;

static uint32_t *codeMemory,*oldMemory,*newMemory,*threadMemory;                    // The same places on this machine
static uint32_t *stackMemory;
static uint8_t *cards;
IN_PSRAM static uint16_t starts[CARDS];                                                      // The first object that starts in each card, as an offset
static uint32_t half;                                                               // Address of the half of the old objects in use
static uint32_t oldNext;                                                            // The next free address in it
static uint32_t codeEnd;
static uint32_t firstCollections = 1;                                               // Where the counts of collections start
static uint32_t root;
static uint32_t handler;                                                            // The Lisp function that errors go to, or 0
static bool isAlways = false;

static inline bool _IsNew(uint32_t a) { return a - newBase < KER_NEW_SIZE; }
static inline bool _IsOld(uint32_t a) { return a - half < KER_HALF; }

/**
 * @brief      Where an address is on this machine
 */
#ifdef RUNTIME
static inline uint32_t *_At(uint32_t a) {
    if (_IsNew(a)) return newMemory + ((a - newBase) >> 2);
    if (a - KER_OLD < 2 * KER_HALF) return oldMemory + ((a - KER_OLD) >> 2);
    if (a - stackBase < KER_STACK_SIZE) return stackMemory + ((a - stackBase) >> 2);
    if (a - threadBase < KER_THREAD_SIZE) return threadMemory + ((a - threadBase) >> 2);
    if (a - KER_CODE < KER_CODE_SIZE) return codeMemory + ((a - KER_CODE) >> 2);
    printf("The kernel was given a bad address, %08X\n",(unsigned)a);
    abort();
}
#else
static inline uint32_t *_At(uint32_t a) { return (uint32_t *)a; }
#endif

static void _End(int code);                                                         // Lisp has finished. It doesn't come back

static inline bool _IsPointer(uint32_t v) { return (v & 3) == 0; }
static inline bool _IsHeader(uint32_t v) { return (v & 7) == 6; }
static inline TYPE _Type(uint32_t header) { return header >> 3 & 31; }

/**
 * @brief      How many words of an object are Lisp values
 */
static inline uint32_t _Slots(uint32_t header) {
    const TYPE t = _Type(header);
    return (t == T_STRING || t == T_BYTES || t == T_WORDS || t == T_BIGNUM || t == T_FLOAT) ? 0 : header >> 8;
}

/**
 * @brief      The bytes that an object takes, with its header, in a multiple of 8
 */
static inline uint32_t _Bytes(uint32_t header) {
    const TYPE t = _Type(header);
    const uint32_t n = header >> 8;
    return (((t == T_STRING || t == T_BYTES) ? n : n * 4) + 4 + 7) & ~7u;
}

static inline uint32_t _Card(uint32_t a) { return (a - KER_OLD) >> CARD_BITS; }
static inline void _Mark(uint32_t a) { if (_IsOld(a)) cards[_Card(a)] = 0; }

/**
 * @brief      Remember where an object starts, so that its card can be looked through
 */
static inline void _Started(uint32_t a) {
    uint16_t *s = &starts[_Card(a)];
    if (*s == NO_START) *s = a & ((1 << CARD_BITS) - 1);
}

// *******************************************************************************************
//
//                                          The collector
//
// *******************************************************************************************

static uint32_t from;                                                               // The half being emptied, or 0 if only new objects are being collected

static inline bool _IsMoving(uint32_t a) { return _IsNew(a) || (from != 0 && a - from < KER_HALF); }

/**
 * @brief      Copy an object, or a list with its conses next to each other, if that is still to be done.
 *
 * @return     The value, which is changed if it is a pointer to something that has moved.
 */
static uint32_t _Copy(uint32_t v) {
    if (!_IsPointer(v) || !_IsMoving(v)) return v;
    const uint32_t tag = v & 4;
    uint32_t *p = _At(v - tag);
    if (p[0] == FORWARD) return p[1];
    if (tag != 0) {
        const uint32_t bytes = _Bytes(p[0]),to = oldNext;
        oldNext += bytes;
        memcpy(_At(to),p,bytes);
        _Started(to);
        p[0] = FORWARD;p[1] = to + 4;
        return to + 4;
    }
    const uint32_t first = oldNext;
    while (true) {
        uint32_t *q = _At(oldNext);
        const uint32_t next = p[1];
        q[0] = p[0];q[1] = next;
        _Started(oldNext);
        p[0] = FORWARD;p[1] = oldNext;
        oldNext += 8;
        if ((next & 7) != 0 || !_IsMoving(next)) break;
        p = _At(next);
        if (p[0] == FORWARD) break;                                                 // The scan will put this one right
        q[1] = oldNext;                                                             // It is copied next
    }
    return first;
}

static void _CopyWords(uint32_t *p,uint32_t count) { for (;count > 0;count--,p++) *p = _Copy(*p); }

static void _Scan(uint32_t a,uint32_t end) {
    while (a < end) {
        uint32_t *p = _At(a);
        if (_IsHeader(p[0])) { _CopyWords(p + 1,_Slots(p[0]));a += _Bytes(p[0]); }
        else { _CopyWords(p,2);a += 8; }
    }
}

/**
 * @brief      Look through one card. An object that starts in it is looked at whole, as its card is marked
 *             whichever slot was changed. Of a long one that started before it, only what is in the card.
 */
static void _ScanCard(uint32_t card,uint32_t end) {
    const uint32_t low = KER_OLD + (card << CARD_BITS);
    uint32_t high = low + (1 << CARD_BITS),c = card;
    if (high > end) high = end;
    if (starts[c] != 0) {
        do { if (c == _Card(half)) break;c--; } while (starts[c] == NO_START);
    }
    if (starts[c] == NO_START) return;
    uint32_t a = KER_OLD + (c << CARD_BITS) + starts[c];
    while (a < high) {
        uint32_t *p = _At(a);
        const bool isObject = _IsHeader(p[0]);
        const uint32_t bytes = isObject ? _Bytes(p[0]) : 8;
        if (a >= low) {
            if (isObject) _CopyWords(p + 1,_Slots(p[0])); else _CopyWords(p,2);
        } else if (isObject && a + bytes > low) {
            const uint32_t slots = _Slots(p[0]),first = (low - a) / 4 - 1;
            const uint32_t last = (high - a) / 4 - 1;
            if (first < slots) _CopyWords(p + 1 + first,((last < slots) ? last : slots) - first);
        }
        a += bytes;
    }
}

typedef struct { uint32_t tag,sp,ra,s0,bindings;bool isPending;uint32_t thrown,values[4],count; } CATCH;
typedef struct { uint32_t symbol,value; } BINDING;
#define MAX_CATCHES         (2000)
#define MAX_BINDINGS        (4000)
IN_PSRAM static CATCH catches[MAX_CATCHES];
IN_PSRAM static BINDING bindings[MAX_BINDINGS];
static uint32_t catchCount = 0,bindingCount = 0;

//
//      Threads. One runs, and what it has is in the ordinary places. For the others all of that is copied
//      out here, with the part of the stack that they were using, and goes back to the same addresses.
//
#define MAX_THREADS         (32)
#define THREAD_HOLD         (160 / 4)                                               // A word of the thread : the fixnum 1 (3) if it mustn't be changed for another
#define HOLDING             (3)
typedef struct {
    bool isUsed,isAsleep,isForever;
    uint32_t wake;                                                                  // When, if it is asleep
    uint32_t x[32],pc,values[16],hold,limit;
    uint32_t *stack,stackWords,stackRoom;
    CATCH *catches;
    uint32_t catchCount,catchRoom;
    BINDING *bindings;
    uint32_t bindingCount,bindingRoom;
} THREAD;
IN_PSRAM static THREAD threads[MAX_THREADS];
static int thisThread = 0;

/**
 * @brief      Copy what the threads that aren't running can reach
 */
static void _ThreadRoots(void) {
    for (int i = 0;i < MAX_THREADS;i++) {
        THREAD *t = &threads[i];
        if (!t->isUsed || i == thisThread) continue;
        _CopyWords(t->x + A0,4);
        t->x[S0] = _Copy(t->x[S0]);t->x[T0] = _Copy(t->x[T0]);
        _CopyWords(t->stack,t->stackWords);
        _CopyWords(t->values,16);
        for (uint32_t j = 0;j < t->catchCount;j++) {
            CATCH *k = &t->catches[j];
            k->tag = _Copy(k->tag);k->s0 = _Copy(k->s0);
            if (k->isPending) { k->thrown = _Copy(k->thrown);_CopyWords(k->values,4); }
        }
        for (uint32_t j = 0;j < t->bindingCount;j++) {
            t->bindings[j].symbol = _Copy(t->bindings[j].symbol);t->bindings[j].value = _Copy(t->bindings[j].value);
        }
    }
}

static void _Roots(void) {
    _CopyWords(x + A0,4);
    x[S0] = _Copy(x[S0]);
    _CopyWords(_At(x[SP]),(stackTop - x[SP]) / 4);
    _CopyWords(threadMemory + 4,16);                                                // The values after the fourth
    for (uint32_t i = 0;i < catchCount;i++) {
        catches[i].tag = _Copy(catches[i].tag);
        catches[i].s0 = _Copy(catches[i].s0);
        if (catches[i].isPending) { catches[i].thrown = _Copy(catches[i].thrown);_CopyWords(catches[i].values,4); }
    }
    for (uint32_t i = 0;i < bindingCount;i++) {
        bindings[i].symbol = _Copy(bindings[i].symbol);
        bindings[i].value = _Copy(bindings[i].value);
    }
    _ThreadRoots();
    root = _Copy(root);handler = _Copy(handler);
}

static void _Fatal(const char *text) { printf("%s\n",text);_End(3); }

static void _FullCollection(void) {
    threadMemory[3] += 2;
    from = half;
    half = (half == KER_OLD) ? KER_OLD + KER_HALF : KER_OLD;
    oldNext = half;
    memset(starts,0xFF,sizeof(starts));
    _Roots();
    for (uint32_t scan = half;scan < oldNext;) { const uint32_t to = oldNext;_Scan(scan,to);scan = to; }
    from = 0;
    memset(cards,1,CARDS);
    x[S3] = newBase;
}

/**
 * @brief      Empty the new objects' memory. Everything still used becomes old.
 */
static void _Collect(void) {
    threadMemory[2] += 2;                                                           // Hash tables want to know that things have moved
    if (half + KER_HALF - oldNext < 2 * KER_NEW_SIZE) {                             // It might not all fit
        _FullCollection();
        if (half + KER_HALF - oldNext < 4 * KER_NEW_SIZE) _Fatal("There is no memory left");
        return;
    }
    const uint32_t start = oldNext;
    from = 0;
    _Roots();
    for (uint32_t c = _Card(half);KER_OLD + (c << CARD_BITS) < start;c++) {
        if (cards[c] == 0) { cards[c] = 1;_ScanCard(c,start); }
    }
    for (uint32_t scan = start;scan < oldNext;) { const uint32_t to = oldNext;_Scan(scan,to);scan = to; }
    x[S3] = newBase;
    memset(newMemory,0xCD,KER_NEW_SIZE);                                            // So that anything missed is noticed
}

static void _Error(const char *what,uint32_t v);

/**
 * @brief      Make an object, or a cons if the header is 0. Its contents are for the caller to fill in.
 *
 * @return     The address of its first word
 */
static uint32_t _Allocate(uint32_t bytes) {
    if (bytes > KER_NEW_SIZE / 4) {
        if (half + KER_HALF - oldNext < bytes + 2 * KER_NEW_SIZE) _FullCollection();
        if (half + KER_HALF - oldNext < bytes + 2 * KER_NEW_SIZE) _Error("there isn't room for something of this many bytes :",bytes * 2 + 1);
        const uint32_t a = oldNext;
        oldNext += bytes;
        _Started(a);
        return a;
    }
    if (isAlways || x[S3] + bytes > x[S4]) _Collect();
    const uint32_t a = x[S3];
    x[S3] += bytes;
    return a;
}

// *******************************************************************************************
//
//                              What compiled code calls, in order
//
// *******************************************************************************************

static void _Name(uint32_t v) {
    if ((v & 7) == 4 && _Type(*_At(v - 4)) == T_SYMBOL) {
        const uint32_t name = _At(v)[2];
        printf("%.*s",(int)(*_At(name - 4) >> 8),(const char *)_At(name));
    } else if (v & 1) printf("%d",(int)((int32_t)v >> 1));
    else if (v == KER_NIL) printf("NIL");
    else printf("<%08X>",(unsigned)v);
}

#define THREAD_KERNEL       (80 / 4)
#define K_SERVICE           (12)
#define K_APPLIED           (14)

static jmp_buf again;                                                               // Back to running compiled code
static uint32_t expected = 0;                                                       // The type that was wanted, if that was the mistake
static uint32_t stackLimit;
static uint32_t limit;                                                              // What it is now, as an error on a full stack is given some more

static uint32_t _MakeString(const char *text) {
    const uint32_t header = (uint32_t)strlen(text) << 8 | T_STRING << 3 | 6,at = _Allocate(_Bytes(header));
    uint32_t *p = _At(at);
    p[_Bytes(header) / 4 - 1] = 0;p[0] = header;
    memcpy(p + 1,text,strlen(text));
    return at + 4;
}

/**
 * @brief      Something went wrong. Call Lisp's function for that, as (function text value type where).
 *             Before there is one, say what and where, and stop.
 */
static void _Error(const char *what,uint32_t v) {
    uint32_t f = ((x[S0] & 7) == 4) ? _At(x[S0])[1] : KER_NIL;
    if ((f & 7) == 4 && _Type(*_At(f - 4)) == T_FUNCTION) f = _At(f)[1];            // A closure's is in the function that it was made from
    if (handler != 0) {
        x[A1] = v;x[A2] = (expected == 0) ? KER_NIL : expected;x[A3] = f;
        x[A0] = KER_NIL;expected = 0;
        x[A0] = _MakeString(what);                                                  // (May collect, which moves the others)
        x[T0] = handler;x[A7] = 4;*pc = *_At(handler);
        longjmp(again,1);
    }
    printf("Error : %s ",what);_Name(v);
    if (expected != 0) { printf(", not a ");_Name(expected); }
    printf(", in ");_Name(f);printf("\n");
    _End(2);
}

static void _KAllocate(void) {
    const uint32_t bytes = x[T0];
    x[S3] -= bytes;                                                                 // It has been added already, and didn't fit
    _Collect();
    x[A5] = x[S3];
    x[S3] += bytes;
}

static void _KArguments(void) { x[S0] = x[T0];_Error("wrong number of arguments,",(x[A7] << 1) | 1); }
static bool _SwitchToAnother(void);

/**
 * @brief      sp was below the limit : another thread is to have a turn, or the stack is full
 */
static void _KPoll(void) {
    threadMemory[0] = limit;
    if (x[SP] >= limit) {
        if (threadMemory[THREAD_HOLD] != HOLDING) _SwitchToAnother();
        return;
    }
    if (limit == stackLimit) threadMemory[0] = limit = limit - 3072;                     // Some more for dealing with it, until something is thrown
    _Error("the stack is full",KER_NIL);
}

static void _KCatch(void) {
    if (catchCount == MAX_CATCHES) _Error("too many catches",1);
    catches[catchCount++] = (CATCH){ .tag = x[A0],.sp = x[SP],.ra = x[RA],.s0 = x[S0],.bindings = bindingCount };
    x[T1] = 0;
}

static void _KUncatch(void) { catchCount--; }

static void _Unbind(uint32_t to) {
    while (bindingCount > to) {
        const BINDING *b = &bindings[--bindingCount];
        _At(b->symbol)[0] = b->value;_Mark(b->symbol);
    }
}

/**
 * @brief      Go to the newest catch with that tag, by way of any clean up before it, which waits there
 *             as a catch that is pending until it calls _KRethrow.
 */
static void _Throw(uint32_t tag) {
    uint32_t i = catchCount;
    while (i > 0 && (catches[i - 1].isPending || catches[i - 1].tag != tag)) i--;
    if (i == 0) _Error("nothing catches",tag);
    while (catches[catchCount - 1].isPending || (catches[catchCount - 1].tag != tag && catches[catchCount - 1].tag != KER_UNBOUND)) catchCount--;
    CATCH *c = &catches[catchCount - 1];
    _Unbind(c->bindings);
    threadMemory[0] = limit = stackLimit;
    x[SP] = c->sp;x[S0] = c->s0;*pc = c->ra;x[T1] = 1;
    if (c->tag == tag) { catchCount--;return; }
    c->isPending = true;c->thrown = tag;c->count = x[A7];
    memcpy(c->values,x + A0,16);
}

static void _KThrow(void) { _Throw(x[A4]); }

static void _KRethrow(void) {
    while (!catches[catchCount - 1].isPending) catchCount--;
    const CATCH c = catches[--catchCount];
    x[A7] = c.count;
    memcpy(x + A0,c.values,16);
    _Throw(c.thrown);
}

static void _KBind(void) {
    if (bindingCount == MAX_BINDINGS) _Error("too many bindings of",x[A1]);
    uint32_t *symbol = _At(x[A1]);
    bindings[bindingCount++] = (BINDING){ x[A1],symbol[0] };
    symbol[0] = x[A0];_Mark(x[A1]);
}

static void _KUnbind(void) { _Unbind(bindingCount - x[T0]); }

/**
 * @brief      The arguments from number t0 on, as a list. Those after the fourth are at t2.
 */
static void _KRest(void) {
    uint32_t list = KER_NIL;
    const uint32_t count = x[A7],first = x[T0];
    if (count > first) {
        const uint32_t bytes = (count - first) * 8;
        if (bytes > KER_NEW_SIZE / 4) _Error("too many arguments,",(count << 1) | 1);
        uint32_t a = _Allocate(bytes);
        const uint32_t *stack = _At(x[T2]);
        list = a;
        for (uint32_t i = first;i < count;i++,a += 8) {
            _At(a)[0] = (i < 4) ? x[A0 + i] : stack[i - 4];
            _At(a)[1] = (i + 1 < count) ? a + 8 : KER_NIL;
        }
    }
    x[A0] = list;
}

static void _KTypeError(void) { expected = x[A1];_Error("the wrong type",x[A0]); }
static void _KUnbound(void) { _Error("there is no value for",x[A0]); }

// *******************************************************************************************
//
//                                  Numbers that aren't fixnums
//
// *******************************************************************************************

#define MAX_DIGITS          (4096)                                                  // About 39,000 decimal digits
typedef struct { int count;uint32_t digits[MAX_DIGITS + 2]; } BIG;                  // Two's complement, the least first

static inline uint32_t _Sign(const BIG *b) { return (b->digits[b->count - 1] >> 31) ? 0xFFFFFFFF : 0; }
static inline uint32_t _Digit(const BIG *b,int n) { return (n < b->count) ? b->digits[n] : _Sign(b); }

static TYPE _TypeOf(uint32_t v) { return ((v & 7) == 4) ? _Type(*_At(v - 4)) : T_SYMBOL; }

static void _ToBig(uint32_t v,BIG *b) {
    if (v & 1) { b->count = 1;b->digits[0] = (uint32_t)((int32_t)v >> 1);return; }
    if (_TypeOf(v) != T_BIGNUM) _Error("not an integer :",v);
    b->count = *_At(v - 4) >> 8;
    if (b->count > MAX_DIGITS) _Error("too big a number",1);
    memcpy(b->digits,_At(v),b->count * 4);
}

static void _Shorten(BIG *b) {
    while (b->count > 1 && b->digits[b->count - 1] == ((b->digits[b->count - 2] >> 31) ? 0xFFFFFFFF : 0)) b->count--;
}

static uint32_t _FromBig(BIG *b) {
    _Shorten(b);
    if (b->count == 1 && (int32_t)b->digits[0] >= -0x40000000 && (int32_t)b->digits[0] < 0x40000000) return b->digits[0] << 1 | 1;
    if (b->count > MAX_DIGITS) _Error("too big a number",1);
    const uint32_t header = b->count << 8 | T_BIGNUM << 3 | 6,at = _Allocate(_Bytes(header));
    uint32_t *p = _At(at);
    p[_Bytes(header) / 4 - 1] = 0;                                                  // What is wasted is always 0, so that worlds are always the same
    p[0] = header;
    memcpy(p + 1,b->digits,b->count * 4);
    return at + 4;
}

/**
 * @brief      a + b, or a - b, which is a + ~b + 1.
 */
static void _Add(const BIG *a,const BIG *b,bool isMinus,BIG *r) {
    uint64_t carry = isMinus;
    r->count = ((a->count > b->count) ? a->count : b->count) + 1;
    for (int i = 0;i < r->count;i++) {
        carry += (uint64_t)_Digit(a,i) + (isMinus ? ~_Digit(b,i) : _Digit(b,i));
        r->digits[i] = carry;carry >>= 32;
    }
}

/**
 * @brief      Make it positive. The top digit is then 0, or at least its top bit is.
 *
 * @return     true if it was negative
 */
static bool _Positive(BIG *b) {
    if (_Sign(b) == 0) return false;
    uint64_t carry = 1;
    b->digits[b->count] = 0xFFFFFFFF;b->count++;
    for (int i = 0;i < b->count;i++) { carry += (uint32_t)~b->digits[i];b->digits[i] = carry;carry >>= 32; }
    return true;
}

static void _Negate(BIG *b) {
    uint64_t carry = 1;
    for (int i = 0;i < b->count;i++) { carry += (uint32_t)~b->digits[i];b->digits[i] = carry;carry >>= 32; }
}

static void _Multiply(BIG *a,BIG *b,BIG *r) {
    const bool isMinus = _Positive(a) != _Positive(b);
    r->count = a->count + b->count;
    if (r->count > MAX_DIGITS) _Error("too big a number",1);
    memset(r->digits,0,r->count * 4);
    for (int i = 0;i < a->count;i++) {
        uint64_t carry = 0;
        for (int j = 0;j < b->count;j++) {
            carry += (uint64_t)a->digits[i] * b->digits[j] + r->digits[i + j];
            r->digits[i + j] = carry;carry >>= 32;
        }
        r->digits[i + b->count] = carry;
    }
    if (isMinus) _Negate(r);
}

/**
 * @brief      a / b, rounded towards 0. a becomes the remainder.
 */
static void _Divide(BIG *a,BIG *b,BIG *q) {
    const bool aMinus = _Positive(a),bMinus = _Positive(b);
    IN_PSRAM static BIG r;
    q->count = a->count;
    if (b->count == 1 || (b->count == 2 && b->digits[1] == 0)) {
        uint64_t left = 0;
        if (b->digits[0] == 0) _Error("division by 0",KER_NIL);
        for (int i = a->count - 1;i >= 0;i--) {
            left = left << 32 | a->digits[i];
            q->digits[i] = left / b->digits[0];left %= b->digits[0];
        }
        a->count = 2;a->digits[0] = left;a->digits[1] = 0;
    } else {
        r.count = b->count + 1;                                                     // A bit at a time
        memset(r.digits,0,r.count * 4);memset(q->digits,0,q->count * 4);
        for (int bit = a->count * 32 - 1;bit >= 0;bit--) {
            for (int i = r.count - 1;i > 0;i--) r.digits[i] = r.digits[i] << 1 | r.digits[i - 1] >> 31;
            r.digits[0] = r.digits[0] << 1 | (a->digits[bit / 32] >> (bit % 32) & 1);
            int i = r.count - 1;
            while (i > 0 && r.digits[i] == _Digit(b,i)) i--;
            if (r.digits[i] < _Digit(b,i)) continue;
            uint64_t carry = 1;
            for (i = 0;i < r.count;i++) { carry += (uint64_t)r.digits[i] + (uint32_t)~_Digit(b,i);r.digits[i] = carry;carry >>= 32; }
            q->digits[bit / 32] |= 1u << (bit % 32);
        }
        *a = r;
    }
    if (aMinus != bMinus) _Negate(q);
    if (aMinus) _Negate(a);
}

static void _Shift(const BIG *a,int by,BIG *r) {
    if (by >= 0) {
        const int words = by / 32,bits = by % 32;
        r->count = a->count + words + 1;
        if (r->count > MAX_DIGITS) _Error("too big a number",1);
        for (int i = 0;i < r->count;i++) {
            const uint32_t here = (i >= words) ? _Digit(a,i - words) : 0,below = (i > words) ? _Digit(a,i - words - 1) : 0;
            r->digits[i] = (bits == 0) ? here : here << bits | below >> (32 - bits);
        }
    } else {
        const int words = (-(int64_t)by) / 32,bits = (-(int64_t)by) % 32;
        r->count = (a->count > words) ? a->count - words : 1;
        for (int i = 0;i < r->count;i++) {
            const uint32_t here = _Digit(a,i + words),above = _Digit(a,i + words + 1);
            r->digits[i] = (bits == 0) ? here : here >> bits | above << (32 - bits);
        }
    }
}

static float _ToFloat(uint32_t v) {
    IN_PSRAM static BIG b;
    float f;
    if (_TypeOf(v) == T_FLOAT) { memcpy(&f,_At(v),4);return f; }
    _ToBig(v,&b);
    double d = (int32_t)b.digits[b.count - 1];
    for (int i = b.count - 2;i >= 0;i--) d = d * 4294967296.0 + b.digits[i];
    return d;
}

static uint32_t _FromFloat(float f) {
    const uint32_t at = _Allocate(8);
    _At(at)[0] = 1 << 8 | T_FLOAT << 3 | 6;
    memcpy(_At(at) + 1,&f,4);
    return at + 4;
}

enum { ADD,SUBTRACT,MULTIPLY,QUOTIENT,REMAINDER,AND,OR,XOR,SHIFT,COMPARE,LENGTH };  // runtime/numbers.lisp has the same

/**
 * @brief      Any arithmetic on two numbers. Comparing gives -1, 0 or 1.
 */
static uint32_t _Arithmetic(int op,uint32_t v,uint32_t w) {
    IN_PSRAM static BIG a,b,r;
    if ((_TypeOf(v) == T_FLOAT || _TypeOf(w) == T_FLOAT) && (op <= QUOTIENT || op == COMPARE)) {
        const float f = _ToFloat(v),g = _ToFloat(w);
        if (op == COMPARE) return (uint32_t)((f > g) - (f < g)) << 1 | 1;
        return _FromFloat((op == ADD) ? f + g : (op == SUBTRACT) ? f - g : (op == MULTIPLY) ? f * g : f / g);
    }
    _ToBig(v,&a);_ToBig(w,&b);
    switch (op) {
        case ADD: case SUBTRACT:    _Add(&a,&b,op == SUBTRACT,&r);break;
        case MULTIPLY:              _Multiply(&a,&b,&r);break;
        case QUOTIENT:              _Divide(&a,&b,&r);break;
        case REMAINDER:             _Divide(&a,&b,&r);return _FromBig(&a);
        case AND: case OR: case XOR:
            r.count = (a.count > b.count) ? a.count : b.count;
            for (int i = 0;i < r.count;i++) {
                const uint32_t p = _Digit(&a,i),q = _Digit(&b,i);
                r.digits[i] = (op == AND) ? p & q : (op == OR) ? p | q : p ^ q;
            }
            break;
        case SHIFT:
            if ((w & 1) == 0) _Error("too far to shift",w);
            _Shift(&a,(int32_t)w >> 1,&r);break;
        case COMPARE: {
            _Add(&a,&b,true,&r);
            const bool isMinus = _Sign(&r) != 0;
            _Shorten(&r);
            return (isMinus ? -1u : (r.count > 1 || r.digits[0] != 0) ? 1u : 0u) << 1 | 1;
        }
        case LENGTH: {
            const uint32_t sign = _Sign(&a);
            _Shorten(&a);
            uint32_t top = a.digits[a.count - 1] ^ sign,n = (a.count - 1) * 32;
            while (top != 0) { n++;top >>= 1; }
            return n << 1 | 1;
        }
        default:
            _Error("no such arithmetic,",op * 2 + 1);
    }
    return _FromBig(&r);
}

// *******************************************************************************************
//
//                                              Files
//
// *******************************************************************************************

static const char *storage = "";

void KERSetStorage(const char *folder) { storage = folder; }

static const char *_FileName(uint32_t v) {
    static char name[512];
    if (_TypeOf(v) != T_STRING) _Error("not a file's name :",v);
    const char *text = (const char *)_At(v);
    snprintf(name,sizeof(name),"%s%.*s",(text[0] == '/') ? storage : "",(int)(*_At(v - 4) >> 8),text);
    return name;
}

static uint32_t _ReadFile(uint32_t name) {
    FILE *f = fopen(_FileName(name),"rb");
    if (f == NULL) return KER_NIL;
    fseek(f,0,SEEK_END);
    const long size = ftell(f);
    fseek(f,0,SEEK_SET);
    const uint32_t header = (uint32_t)size << 8 | T_STRING << 3 | 6;
    if (size < 0 || size > KER_HALF / 2) { fclose(f);return KER_NIL; }
    const uint32_t at = _Allocate(_Bytes(header));
    uint32_t *p = _At(at);
    p[_Bytes(header) / 4 - 1] = 0;p[0] = header;
    const bool isOkay = fread(p + 1,1,size,f) == (size_t)size;
    fclose(f);
    return isOkay ? at + 4 : KER_NIL;
}

static void _MakeCode(uint32_t from,uint32_t bytes);

/**
 * @brief      Put new instructions with the rest of the code.
 *
 * @return     Where they are, which Lisp keeps as the first slot of a function
 */
static uint32_t _AddCode(uint32_t bytes) {
    if (_TypeOf(bytes) != T_BYTES) _Error("not code :",bytes);
    const uint32_t size = *_At(bytes - 4) >> 8,at = codeEnd;
    if (at + size + 4 > KER_CODE + KER_CODE_SIZE) _Error("there is no room for more code",KER_NIL);
    memcpy(_At(at),_At(bytes),size);
    codeEnd = (at + size + 3) & ~3u;
    _MakeCode(at,size);
    return at;
}

static void *_MakeRoom(uint32_t size);

static bool _WriteFile(uint32_t name,uint32_t bytes) {
    if (_TypeOf(bytes) != T_BYTES && _TypeOf(bytes) != T_STRING) _Error("can't be written :",bytes);
    FILE *f = fopen(_FileName(name),"wb");
    if (f == NULL) return false;
    const uint32_t size = *_At(bytes - 4) >> 8;
    const bool isOkay = fwrite(_At(bytes),1,size,f) == size;
    return fclose(f) == 0 && isOkay;
}

/**
 * @brief      Give the special variables back their values outside every binding, or the other way round.
 */
static void _SwapBindings(bool isOut) {
    for (uint32_t i = 0;i < bindingCount;i++) {
        BINDING *b = &bindings[isOut ? bindingCount - 1 - i : i];
        uint32_t *symbol = _At(b->symbol);
        const uint32_t v = symbol[0];
        symbol[0] = b->value;b->value = v;
        _Mark(b->symbol);
    }
}

/**
 * @brief      Save everything, as a world that starts by calling a function. A new file is written, and
 *             only then does it take the place of the old one.
 *
 * @return     false if it can't be written
 */
static bool _SaveWorld(void) {
    if (_TypeOf(x[A2]) != T_FUNCTION) _Error("not a function :",x[A2]);             // (A1 is the name, and A2 the function)
    do { _FullCollection(); } while (half != KER_OLD);                              // A world is always in the first half
    char name[512],temporary[520];
    snprintf(name,sizeof(name),"%s",_FileName(x[A1]));
    snprintf(temporary,sizeof(temporary),"%s.new",name);
    KERWORLD w = { .version = KER_VERSION,.codeSize = codeEnd - KER_CODE,.oldSize = oldNext - KER_OLD,.start = x[A2],.root = root,
                   .handler = handler,.collections = threadMemory[2] + threadMemory[3] };
    memcpy(w.name,KER_NAME,8);
    FILE *f = fopen(temporary,"wb");
    if (f == NULL) { fprintf(stderr,"%s can't be made : %s\n",temporary,strerror(errno));return false; }
    _SwapBindings(true);
    bool isOkay = fwrite(&w,sizeof(w),1,f) == 1 && fwrite(codeMemory,1,w.codeSize,f) == w.codeSize &&
                  fwrite(oldMemory,1,w.oldSize,f) == w.oldSize;
    _SwapBindings(false);
    isOkay = fclose(f) == 0 && isOkay;
    if (!isOkay) { fprintf(stderr,"The world can't be written : %s\n",strerror(errno));remove(temporary);return false; }
    remove(name);                                                                   // The card's files can't be renamed over another. KERLoadWorld() knows
    return rename(temporary,name) == 0;
}

/**
 * @brief      How big a file is, as a fixnum. A folder is -1, and if there is nothing there it is NIL.
 */
static uint32_t _FileSize(uint32_t name) {
    struct stat s;
    if (stat(_FileName(name),&s) != 0) return KER_NIL;
    return S_ISDIR(s.st_mode) ? 0xFFFFFFFF : (uint32_t)s.st_size << 1 | 1;
}

static bool _MakeFolder(const char *name) {
    #ifdef _WIN32
    return mkdir(name) == 0;                                                        // Windows (MinGW) has no permissions argument.
    #else
    return mkdir(name,0777) == 0;
    #endif
}

static bool _RenameFile(uint32_t from,uint32_t to) {
    char name[512];
    snprintf(name,sizeof(name),"%s",_FileName(from));
    return rename(name,_FileName(to)) == 0;
}

/**
 * @brief      The names in a folder, each with a new line after it, and folders with a / before that.
 *
 * @return     A string, or NIL if it can't be read
 */
static uint32_t _ReadFolder(uint32_t name) {
    char folder[512],path[800];
    snprintf(folder,sizeof(folder),"%s",_FileName(name));
    DIR *d = opendir(folder);
    if (d == NULL) return KER_NIL;
    char *text = _MakeRoom(1);
    uint32_t size = 0;
    for (struct dirent *f = readdir(d);f != NULL && text != NULL;f = readdir(d)) {
        if (strcmp(f->d_name,".") == 0 || strcmp(f->d_name,"..") == 0) continue;
        struct stat s;
        snprintf(path,sizeof(path),"%s/%s",folder,f->d_name);
        const bool isFolder = stat(path,&s) == 0 && S_ISDIR(s.st_mode);
        char *more = _MakeRoom(size + strlen(f->d_name) + 3);
        if (more != NULL) { memcpy(more,text,size);size += sprintf(more + size,"%s%s\n",f->d_name,isFolder ? "/" : ""); }
        free(text);
        text = more;
    }
    closedir(d);
    if (text == NULL) _Error("there is no memory for the folder",name);
    text[size] = '\0';
    const uint32_t s = _MakeString(text);
    free(text);
    return s;
}

/**
 * @brief      The functions of floats. The second number is only for some.
 */
static uint32_t _FloatFunction(int op,uint32_t v,uint32_t w) {
    const float f = _ToFloat(v);
    switch (op) {
        case 0:     return _FromFloat(sqrtf(f));
        case 1:     return _FromFloat(expf(f));
        case 2:     return _FromFloat(logf(f));
        case 3:     return _FromFloat(sinf(f));
        case 4:     return _FromFloat(cosf(f));
        case 5:     return _FromFloat(tanf(f));
        case 6:     return _FromFloat(asinf(f));
        case 7:     return _FromFloat(acosf(f));
        case 8:     return _FromFloat(atan2f(f,_ToFloat(w)));
        case 9:     return _FromFloat(powf(f,_ToFloat(w)));
        default:    _Error("no such function,",op * 2 + 1);
    }
    return KER_NIL;
}

/**
 * @brief      A float as the shortest text that is read back as the same one. There is always a point, and
 *             an exponent if it is very big or small.
 */
static uint32_t _FloatText(uint32_t v) {
    char text[80],digits[64];
    const float f = _ToFloat(v);
    if (isnan(f) || isinf(f)) return _MakeString(isnan(f) ? "#<Not a number>" : (f < 0) ? "#<-Infinity>" : "#<Infinity>");
    int n = 0;
    do snprintf(text,sizeof(text),"%.*e",n++,f); while (n < 9 && strtof(text,NULL) != f); // d.ddde+dd
    const int power = atoi(strchr(text,'e') + 1);
    if (f != 0 && (power < -3 || power > 6)) {
        *strchr(text,'e') = '\0';
        snprintf(digits,sizeof(digits),"%.40s%s",text,(strchr(text,'.') == NULL) ? ".0" : "");
        snprintf(text,sizeof(text),"%se%d",digits,power);
    } else snprintf(text,sizeof(text),"%.*f",(n - 1 - power > 1) ? n - 1 - power : 1,f);
    return _MakeString(text);
}

/**
 * @brief      Read a float. Lisp has made sure that it looks like one.
 */
static uint32_t _ReadFloat(uint32_t s) {
    char text[64];
    if (_TypeOf(s) != T_STRING) _Error("not a string :",s);
    snprintf(text,sizeof(text),"%.*s",(int)(*_At(s - 4) >> 8),(const char *)_At(s));
    return _FromFloat(strtof(text,NULL));
}

static void _WriteOut(int c) { putchar(c); }
static int _ReadIn(void) { return getchar(); }
static void (*writer)(int) = _WriteOut;
static int (*reader)(void) = _ReadIn;
static void _Rest(void);

void KERSetText(void (*write)(int),int (*read)(void)) { writer = write;reader = read; }

static uint32_t _Now(void);

static KERDEVICE device = NULL;

void KERSetDevice(KERDEVICE f) { device = f; }

/**
 * @brief      Call the function for everything that isn't Lisp's : (26 operation numbers data). Numbers is a
 *             vector of whole numbers, which can be changed, and data is NIL, or a string or bytes.
 *
 * @return     What it returned, as a fixnum. If there is no such function, or no such operation, it is NIL.
 */
static uint32_t _Device(uint32_t operation,uint32_t numbers,uint32_t data) {
    int32_t n[KER_DEVICE_NUMBERS];
    uint32_t count = 0,size = 0;
    uint8_t *bytes = NULL;
    if (numbers != KER_NIL) {
        if (_TypeOf(numbers) != T_VECTOR) _Error("not a vector :",numbers);
        count = *_At(numbers - 4) >> 8;
        if (count > KER_DEVICE_NUMBERS) _Error("too many numbers in",numbers);
        for (uint32_t i = 0;i < count;i++) {
            const uint32_t v = _At(numbers)[i];
            if ((v & 1) == 0 && v != KER_NIL) _Error("not a small whole number :",v);
            n[i] = (v == KER_NIL) ? 0 : (int32_t)v >> 1;
        }
    }
    if (data != KER_NIL) {
        if (_TypeOf(data) != T_STRING && _TypeOf(data) != T_BYTES) _Error("not a string :",data);
        bytes = (uint8_t *)_At(data);size = *_At(data - 4) >> 8;
    }
    const int32_t r = (device == NULL) ? KER_NO_DEVICE : device((int32_t)operation >> 1,n,count,bytes,size);
    for (uint32_t i = 0;i < count;i++) _At(numbers)[i] = (uint32_t)n[i] << 1 | 1;
    return (r == KER_NO_DEVICE) ? KER_NIL : (uint32_t)r << 1 | 1;
}

/**
 * @brief      Copy some memory out, with more room for it if it needs it
 */
static void *_Keep(void *to,uint32_t *room,const void *from,uint32_t count,uint32_t size) {
    if (count > *room) {
        free(to);
        to = _MakeRoom((count + 64) * size);
        *room = count + 64;
        if (to == NULL) _Fatal("There is no memory left for a thread");
    }
    memcpy(to,from,count * size);
    return to;
}

/**
 * @brief      Take the running thread's things out, or put another's in
 */
static void _TakeOut(void) {
    THREAD *t = &threads[thisThread];
    memcpy(t->x,x,sizeof(t->x));t->pc = *pc;
    memcpy(t->values,threadMemory + 4,sizeof(t->values));
    t->hold = threadMemory[THREAD_HOLD];t->limit = limit;
    t->stackWords = (stackTop - x[SP]) / 4;
    t->stack = _Keep(t->stack,&t->stackRoom,_At(x[SP]),t->stackWords,4);
    t->catches = _Keep(t->catches,&t->catchRoom,catches,catchCount,sizeof(CATCH));t->catchCount = catchCount;
    _SwapBindings(true);
    t->bindings = _Keep(t->bindings,&t->bindingRoom,bindings,bindingCount,sizeof(BINDING));t->bindingCount = bindingCount;
}

static void _PutIn(int n) {
    const THREAD *t = &threads[n];
    const uint32_t s3 = x[S3],s4 = x[S4];                                           // The new objects belong to them all
    memcpy(x,t->x,sizeof(t->x));*pc = t->pc;
    x[S3] = s3;x[S4] = s4;
    memcpy(threadMemory + 4,t->values,sizeof(t->values));
    threadMemory[THREAD_HOLD] = t->hold;threadMemory[0] = limit = t->limit;
    if (t->stackWords != 0) memcpy(_At(x[SP]),t->stack,t->stackWords * 4);
    memcpy(catches,t->catches,t->catchCount * sizeof(CATCH));catchCount = t->catchCount;
    memcpy(bindings,t->bindings,t->bindingCount * sizeof(BINDING));bindingCount = t->bindingCount;
    _SwapBindings(false);
    thisThread = n;
}

static bool _CanRun(const THREAD *t) {
    return t->isUsed && (!t->isAsleep || (!t->isForever && (int32_t)(_Now() - t->wake) >= 0));
}

/**
 * @brief      Go to the next thread that can run, in turn.
 *
 * @return     false if there isn't one
 */
static bool _SwitchToAnother(void) {
    for (int i = 1;i < MAX_THREADS;i++) {
        const int n = (thisThread + i) % MAX_THREADS;
        if (!_CanRun(&threads[n])) continue;
        _TakeOut();
        _PutIn(n);
        return true;
    }
    return false;
}

/**
 * @brief      This thread has to wait. It will ask for the same service again when it next runs, and
 *             meanwhile another does, or nothing.
 */
static void _Wait(void) {
    *pc = threadMemory[THREAD_KERNEL + K_SERVICE];
    if (!_SwitchToAnother()) _Rest();
}

/**
 * @brief      Make a thread, which starts by calling a function that never returns.
 *
 * @return     its number, or -1 if there are too many
 */
static int _MakeThread(uint32_t function) {
    if (_TypeOf(function) != T_FUNCTION) _Error("not a function :",function);
    for (int i = 1;i < MAX_THREADS;i++) {
        THREAD *t = &threads[i];
        if (t->isUsed) continue;
        memcpy(t->x,x,sizeof(t->x));
        for (int j = 0;j < 4;j++) t->x[A0 + j] = KER_NIL;
        for (int j = 0;j < 16;j++) t->values[j] = KER_NIL;
        t->x[SP] = stackTop;t->x[S0] = t->x[T0] = function;t->x[A7] = 0;t->x[RA] = 0;
        t->pc = *_At(function);
        t->stackWords = t->catchCount = t->bindingCount = 0;
        t->hold = 1;t->limit = stackLimit;
        t->isAsleep = t->isForever = false;t->isUsed = true;
        return i;
    }
    return -1;
}

/**
 * @brief      Sleep, for so many milliseconds, or if that is negative until something wakes it.
 */
static void _Sleep(int32_t ms) {
    THREAD *t = &threads[thisThread];
    if (!t->isAsleep) { t->isAsleep = true;t->isForever = ms < 0;t->wake = _Now() + ms; }
    else if (_CanRun(t)) { t->isAsleep = false;x[A0] = KER_NIL;return; }
    _Wait();
}

/**
 * @brief      End a thread. If it is the one that is running, another goes on, or waits to.
 */
static void _EndThread(int n) {
    if (n <= 0 || n >= MAX_THREADS || !threads[n].isUsed) return;
    if (n != thisThread) { threads[n].isUsed = false;return; }
    threads[n].isAsleep = threads[n].isForever = true;
    if (_SwitchToAnother()) threads[n].isUsed = false; else _Wait();                // (If all are asleep it asks for this again)
}

/**
 * @brief      Make another thread call a function, instead of what it was going to do next. It never goes back,
 *             so the function has to throw to something.
 */
static void _InterruptThread(int n,uint32_t function) {
    if (n < 0 || n >= MAX_THREADS || !threads[n].isUsed || n == thisThread) return;
    if (_TypeOf(function) != T_FUNCTION) _Error("not a function :",function);
    THREAD *t = &threads[n];
    t->isAsleep = t->isForever = false;
    t->x[RA] = t->pc;t->x[T0] = function;t->x[A7] = 0;
    t->pc = *_At(function);
}

/**
 * @brief      What a word of this thread's stack is, counted from the last to be put there
 *
 * @return     0 there is no such word, 1 a Lisp value, 2 a place in the code, 3 one in the stack, or 4 for the
 *             place that a function which apply called goes back to
 */
static int _StackKind(uint32_t n) {
    if (n >= (stackTop - x[SP]) / 4) return 0;
    const uint32_t v = _At(x[SP])[n];
    if (v == threadMemory[THREAD_KERNEL + K_APPLIED]) return 4;
    if (v == KER_NIL || (v & 1) != 0) return 1;
    if (v - KER_CODE < KER_CODE_SIZE) return 2;
    if (v - stackBase <= KER_STACK_SIZE) return 3;
    return (_IsNew(v & ~7u) || _IsOld(v & ~7u) || (v & 7) == 2) ? 1 : 3;            // (Anything else is an address of C's)
}

static void _FirstThread(void) {
    for (int i = 0;i < MAX_THREADS;i++) threads[i].isUsed = threads[i].isAsleep = false;
    threads[0].isUsed = true;thisThread = 0;
    threadMemory[THREAD_HOLD] = 1;
    limit = stackLimit;
}

/**
 * @brief      Everything else, which is called as (%service number a b c)
 */
static void _KService(void) {
    const uint32_t *a = x + A1;
    switch ((int32_t)x[A0] >> 1) {
        case 0:
            _End((int32_t)a[0] >> 1);
            return;
        case 1:
            writer((int32_t)a[0] >> 1);break;
        case 2: {
            if ((a[1] & 1) == 0 || (int32_t)a[1] < 0) _Error("not a size :",a[1]);
            if (a[1] >> 1 > KER_HALF / 2) _Error("there isn't room for something of size",a[1]);
            const uint32_t type = a[0] >> 1,n = a[1] >> 1,header = n << 8 | type << 3 | 6; // (2 type size fill)
            const uint32_t bytes = _Bytes(header),at = _Allocate(bytes);
            uint32_t *p = _At(at);
            const bool isRaw = n != 0 && _Slots(header) == 0;
            const uint32_t fill = isRaw ? 0x01010101u * (uint8_t)(a[2] >> 1) : a[2];
            p[0] = header;
            for (uint32_t i = 1;i < bytes / 4;i++) p[i] = (type == T_WORDS || type == T_BIGNUM) ? 0 : fill;
            _Mark(at);
            x[A0] = at + 4;
            break;
        }
        case 3:
            _FullCollection();break;
        case 4:
            x[A0] = _Arithmetic(a[0] >> 1,a[1],a[2]);break;
        case 5:
            x[A0] = _ReadFile(a[0]);break;
        case 6:
            x[A0] = _WriteFile(a[0],a[1]) ? 1 : KER_NIL;break;
        case 7: {
            x[A0] = _AddCode(a[0]);break;
        }
        case 8:
            handler = a[0];break;
        case 9:
        {
            const int c = reader();
            threads[thisThread].isAsleep = false;
            if (c != KER_NOTHING) { x[A0] = (uint32_t)c << 1 | 1;break; }
            threads[thisThread].isAsleep = true;threads[thisThread].isForever = false;
            threads[thisThread].wake = _Now() + 5;
            _Wait();
            break;
        }
        case 10:                                                                    // Old objects, in K
            x[A0] = ((oldNext - half) / 1024) << 1 | 1;break;
        case 11:
            x[A0] = _SaveWorld() ? 1 : KER_NIL;break;
        case 12:
            x[A0] = (uint32_t)_MakeThread(a[0]) << 1 | 1;break;
        case 13:
            _Sleep((int32_t)a[0] >> 1);break;
        case 14:
            _EndThread((int32_t)a[0] >> 1);break;
        case 15:
            x[A0] = thisThread << 1 | 1;break;
        case 16:                                                                    // Milliseconds, which start again after six days
            x[A0] = (_Now() & 0x1FFFFFFF) << 1 | 1;break;
        case 17: {
            const uint32_t n = a[0] >> 1;
            if (n < MAX_THREADS) { threads[n].isForever = false;threads[n].wake = _Now(); }
            break;
        }
        case 18:
            x[A0] = _FileSize(a[0]);break;
        case 19:
            x[A0] = (remove(_FileName(a[0])) == 0) ? 1 : KER_NIL;break;
        case 20:
            x[A0] = _RenameFile(a[0],a[1]) ? 1 : KER_NIL;break;
        case 21:
            x[A0] = _MakeFolder(_FileName(a[0])) ? 1 : KER_NIL;break;
        case 22:
            x[A0] = _ReadFolder(a[0]);break;
        case 23:
            x[A0] = _FloatFunction((int32_t)a[0] >> 1,a[1],a[2]);break;
        case 24:
            x[A0] = _FloatText(a[0]);break;
        case 25:
            x[A0] = _ReadFloat(a[0]);break;
        case 28:
            x[A0] = (_StackKind(a[0] >> 1) == 1) ? _At(x[SP])[a[0] >> 1] : KER_NIL;break;
        case 29:
            x[A0] = (uint32_t)_StackKind(a[0] >> 1) << 1 | 1;break;
        case 27:
            _InterruptThread((int32_t)a[0] >> 1,a[1]);break;
        case 26:
            x[A0] = _Device(a[0],a[1],a[2]);break;
        default:
            _Error("no such service,",x[A0]);
    }
}

/**
 * @brief      Call a function (a0) with a list of arguments (a1), of any length. Those after the fourth go
 *             on the stack, and above them what is needed to get back : the function returns to _KApplied,
 *             with how many there are in s0.
 */
static void _KApply(void) {
    uint32_t f = x[A0],list = x[A1],count = 0;
    if ((f & 7) == 4 && _Type(*_At(f - 4)) == T_SYMBOL) { x[T2] = f;f = _At(f)[1]; }
    if ((f & 7) != 4 || _Type(*_At(f - 4)) != T_FUNCTION) _Error("not a function :",f);
    for (uint32_t l = list;l != KER_NIL;l = _At(l)[1]) { if ((l & 7) != 0) _Error("a list ends in",l);count++; }
    const uint32_t extra = (count > 4) ? count - 4 : 0,room = (extra + 3 + 3) & ~3u,old = x[SP];
    if (old < limit + room * 4) _Error("the stack is full",KER_NIL);
    x[SP] -= room * 4;
    uint32_t *stack = _At(x[SP]);
    for (uint32_t i = 0;i < room;i++) stack[i] = KER_NIL;
    for (uint32_t i = 0;i < count;i++) {
        const uint32_t *cons = _At(list);
        if (i < 4) x[A0 + i] = cons[0]; else stack[i - 4] = cons[0];
        list = cons[1];
    }
    stack[extra] = x[RA];stack[extra + 1] = x[S0];stack[extra + 2] = old;
    x[S0] = extra << 1 | 1;x[T0] = f;x[A7] = count;
    x[RA] = threadMemory[THREAD_KERNEL + K_APPLIED];
    *pc = *_At(f);
}

static void _KApplied(void) {
    const uint32_t *stack = _At(x[SP]) + (x[S0] >> 1);
    *pc = stack[0];x[S0] = stack[1];x[SP] = stack[2];
}

static void (* const kernel[])(void) = {
    _KAllocate,_KArguments,_KPoll,_KCatch,_KUncatch,_KThrow,_KRethrow,_KBind,_KUnbind,_KRest,_KTypeError,_KUnbound,_KService,
    _KApply,_KApplied
};
#define KERNEL_COUNT        (sizeof(kernel) / sizeof(kernel[0]))

// *******************************************************************************************
//
//                                          Running it
//
// *******************************************************************************************

void KERCollectAlways(bool always) { isAlways = always; }

typedef struct { FILE *f;const uint8_t *at;uint32_t left; } SOURCE;                  // A file, or if that is NULL what is in memory

static bool _Read(SOURCE *s,void *to,uint32_t size) {
    if (s->f != NULL) return fread(to,1,size,s->f) == size;
    if (size > s->left) return false;
    memcpy(to,s->at,size);
    s->at += size;s->left -= size;
    return true;
}

static bool _LoadWorld(SOURCE s) {
    KERWORLD w;
    if (s.f == NULL && s.at == NULL) return false;
    bool isOkay = _Read(&s,&w,sizeof(w)) && memcmp(w.name,KER_NAME,8) == 0 && w.version == KER_VERSION &&
                  w.codeSize <= KER_CODE_SIZE && w.oldSize <= KER_HALF;
    isOkay = isOkay && _Read(&s,codeMemory,w.codeSize) && _Read(&s,oldMemory,w.oldSize);
    if (s.f != NULL) fclose(s.f);
    if (!isOkay) return false;
    codeEnd = KER_CODE + w.codeSize;half = KER_OLD;oldNext = KER_OLD + w.oldSize;root = w.root;
    firstCollections = w.collections + 2;
    memset(cards,1,CARDS);
    memset(starts,0xFF,sizeof(starts));
    for (uint32_t a = KER_OLD;a < oldNext;) { const uint32_t h = *_At(a);_Started(a);a += _IsHeader(h) ? _Bytes(h) : 8; }
    threadMemory[1] = w.start;
    _MakeCode(KER_CODE,w.codeSize);
    handler = w.handler;catchCount = bindingCount = 0;
    return true;
}

/**
 * @brief      Load a world. If the power went while it was being saved, there may only be the new file.
 */
bool KERLoadWorld(const char *name) {
    char temporary[520];
    snprintf(temporary,sizeof(temporary),"%s.new",name);
    return _LoadWorld((SOURCE) { .f = fopen(name,"rb") }) || _LoadWorld((SOURCE) { .f = fopen(temporary,"rb") });
}
bool KERLoadWorldFrom(const void *world,uint32_t size) { return _LoadWorld((SOURCE) { .at = world,.left = size }); }

/**
 * @brief      The registers as Lisp expects them, before its first instruction
 */
static uint32_t _FirstRegisters(uint32_t end) {
    const uint32_t start = threadMemory[1];
    threadMemory[2] = threadMemory[3] = firstCollections;
    for (int i = A0;i < A0 + 4;i++) x[i] = KER_NIL;
    for (int i = 0;i < 16;i++) threadMemory[4 + i] = KER_NIL;
    x[SP] = stackTop;x[S1] = threadBase;x[S2] = KER_NIL;
    x[S3] = newBase;x[S4] = newBase + (isAlways ? 0 : KER_NEW_SIZE);x[S5] = cardsBase;
    x[T0] = x[S0] = start;x[A7] = 0;x[RA] = end;
    return *_At(start);
}

#ifdef RUNTIME

// ---------------------------------------- The PC ----------------------------------------

static RISCV cpu;

static bool isRunning = false,isResting = false,wasResting = false;
static int ended = 0;

static void _End(int code) { fflush(stdout);ended = code;isRunning = false;longjmp(again,1); }
static void _Rest(void) { isResting = true; }
static void _MakeCode(uint32_t from,uint32_t bytes) {}
static void *_MakeRoom(uint32_t size) { return malloc(size); }

static uint32_t _Now(void) {
    struct timeval t;
    gettimeofday(&t,NULL);
    return (uint32_t)((uint64_t)t.tv_sec * 1000 + t.tv_usec / 1000);
}

bool KERInitialise(void) {
    codeMemory = calloc(1,KER_CODE_SIZE + RV_SPARE);oldMemory = calloc(1,2 * KER_HALF + RV_SPARE);
    newMemory = calloc(1,KER_NEW_SIZE + RV_SPARE);threadMemory = calloc(1,KER_THREAD_SIZE + KER_STACK_SIZE + CARDS + RV_SPARE);
    if (codeMemory == NULL || oldMemory == NULL || newMemory == NULL || threadMemory == NULL) return false;
    stackMemory = threadMemory + KER_THREAD_SIZE / 4;
    cards = (uint8_t *)stackMemory + KER_STACK_SIZE;
    newBase = 0x4FF40000;threadBase = 0x4FF80000;                                   // Somewhere like the board's
    stackBase = threadBase + KER_THREAD_SIZE;stackTop = cardsBase = stackBase + KER_STACK_SIZE;
    return RVAddMemory(KER_CODE,KER_CODE_SIZE,codeMemory) && RVAddMemory(newBase,KER_NEW_SIZE,newMemory) &&
           RVAddMemory(threadBase,KER_THREAD_SIZE + KER_STACK_SIZE + CARDS,threadMemory) &&
           RVAddMemory(KER_OLD,2 * KER_HALF,oldMemory);
}

void KERStart(void) {
    RVReset(&cpu);
    x = cpu.x;pc = &cpu.pc;
    for (uint32_t i = 0;i < KERNEL_COUNT;i++) threadMemory[THREAD_KERNEL + i] = 16 + 4 * i; // Not 0, which is the end
    threadMemory[0] = stackLimit = stackBase + 4096;                                // With some to spare
    cpu.pc = _FirstRegisters(0);
    _FirstThread();
    isRunning = true;
}

bool KERUpdate(uint64_t count) {
    wasResting = false;
    setjmp(again);
    while (isRunning) {
        const RVSTOP why = RVRun(&cpu,count);
        if (why == RV_LIMIT) { threadMemory[0] = UINT32_MAX;return true; }          // Another thread's turn
        if (why != RV_KERNEL) {
            printf("The processor stopped (%d) at %08X, address %08X, ra %08X\n",why,cpu.pc,cpu.badAddress,x[RA]);
            _Error("stopped",1);
        }
        const uint32_t n = (cpu.pc - 16) / 4;
        if (cpu.pc == 0) _End(0);
        if (n >= KERNEL_COUNT) _Error("no such kernel call,",n * 2 + 1);
        cpu.pc = x[RA];
        kernel[n]();
        x[0] = 0;
        if (isResting) { isResting = false;wasResting = true;return true; }
    }
    return false;
}

int KERRun(void) {
    KERStart();
    while (KERUpdate(500000)) { if (wasResting) nanosleep(&(struct timespec){ 0,1000000 },NULL); }
    return ended;
}

#else

// --------------------------------------- The board ---------------------------------------
//
//      Compiled code calls one of _KernelCalls, which puts the registers in the thread (their places are
//      REGISTERS / 4 on), and calls KERCall() on the kernel's own stack. That is the bottom of the task's
//      stack, and Lisp's is above it, as the processor stops anything whose sp is outside its task's stack.
//      Then the registers are taken back, and x0's place says where to go on from.
//
//      gp and tp are C's, and Lisp leaves them alone. So interrupts can come at any time.
//

#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "esp_heap_caps.h"
#include "esp_cache.h"
#include "esp_timer.h"

#define LINE                (128)
#define REGISTERS           (512)
#define KERNEL_STACK        (12 * 1024)
#define LISP_CORE           (0)
#define LISP_PRIORITY       (1)

extern uint8_t _KernelCalls[];
void _KernelEnter(uint32_t *thread,uint32_t lispStart);

asm(
    ".section .iram1,\"ax\"\n"
    ".option push\n.option norvc\n.balign 4\n"
    ".global _KernelCalls\n_KernelCalls:\n"
    ".set n,0\n.rept 32\n li t1,n\n j 1f\n .set n,n+1\n.endr\n"
    ".option pop\n"
    "1: sw ra,512+4(s1)\n sw sp,512+8(s1)\n sw t0,512+20(s1)\n sw t2,512+28(s1)\n sw s0,512+32(s1)\n"
    " sw a0,512+40(s1)\n sw a1,512+44(s1)\n sw a2,512+48(s1)\n sw a3,512+52(s1)\n sw a4,512+56(s1)\n"
    " sw a5,512+60(s1)\n sw a6,512+64(s1)\n sw a7,512+68(s1)\n sw s3,512+76(s1)\n"
    " lw sp,512+128(s1)\n mv a0,t1\n call KERCall\n"
    "2: lw t3,512(s1)\n lw ra,512+4(s1)\n lw sp,512+8(s1)\n lw t0,512+20(s1)\n lw t1,512+24(s1)\n lw t2,512+28(s1)\n"
    " lw s0,512+32(s1)\n lw a0,512+40(s1)\n lw a1,512+44(s1)\n lw a2,512+48(s1)\n lw a3,512+52(s1)\n lw a4,512+56(s1)\n"
    " lw a5,512+60(s1)\n lw a6,512+64(s1)\n lw a7,512+68(s1)\n lw s3,512+76(s1)\n"
    " jr t3\n"
    ".global _KernelEnter\n_KernelEnter:\n"
    " mv s1,a0\n lw s2,512+72(s1)\n lw s4,512+80(s1)\n lw s5,512+84(s1)\n j 2b\n"
    ".text\n"
);

static TaskHandle_t waiting = NULL,task = NULL;
static volatile bool isRunning = false;
static int ended = 0;

static void _Rest(void) { vTaskDelay(pdMS_TO_TICKS(5)); }
static uint32_t _Now(void) { return (uint32_t)(esp_timer_get_time() / 1000); }
static void *_MakeRoom(uint32_t size) { return heap_caps_malloc(size,MALLOC_CAP_SPIRAM); }

static void _End(int code) {
    fflush(stdout);
    ended = code;isRunning = false;
    if (waiting != NULL) xTaskNotifyGive(waiting);
    while (true) vTaskSuspend(NULL);                                                // KERStart() deletes it
}

void KERCall(uint32_t n) {
    *pc = x[RA];
    if (n >= KERNEL_COUNT) _Error("no such kernel call,",n * 2 + 1);
    if (setjmp(again) == 0) kernel[n]();
}

/**
 * @brief      The code has been written as data. Put it where instructions are fetched from.
 */
static void _MakeCode(uint32_t from,uint32_t bytes) {
    const uint32_t first = from & ~(LINE - 1),size = ((from + bytes + LINE - 1) & ~(LINE - 1)) - first;
    esp_cache_msync((void *)first,size,ESP_CACHE_MSYNC_FLAG_DIR_C2M);
    esp_cache_msync((void *)first,size,ESP_CACHE_MSYNC_FLAG_DIR_M2C | ESP_CACHE_MSYNC_FLAG_TYPE_INST);
}

/**
 * @brief      Get a block of PSRAM at one address, by filling up what is before it for a moment. The allocator
 *             rounds sizes up, to 256K for the biggest, but not powers of two, so the pieces are those.
 */
static bool _GetAt(uint32_t address,size_t size) {
    void *fill[40];
    int n = 0;
    void *p = heap_caps_aligned_alloc(LINE,size,MALLOC_CAP_SPIRAM);
    uint32_t next = (uint32_t)p;
    if (p != NULL && next != address) {
        heap_caps_free(p);
        while (n < 40 && next < address && address - next >= 2048) {                // The last bit is left for the alignment
            uint32_t piece = 1024;
            while (piece * 2 <= address - next - 512) piece *= 2;
            fill[n] = heap_caps_malloc(piece,MALLOC_CAP_SPIRAM);
            if (fill[n] == NULL) break;
            const uint32_t end = (uint32_t)fill[n++] + piece;
            if (end > next && end <= address) next = end;                           // (It could be from a gap further down)
        }
        p = heap_caps_aligned_alloc(4096,size,MALLOC_CAP_SPIRAM);
    }
    while (n > 0) heap_caps_free(fill[--n]);
    if ((uint32_t)p == address) return true;
    printf("The kernel wanted %08X, and got %p. The filling ended at %08X\n",(unsigned)address,p,(unsigned)next);
    heap_caps_free(p);
    return false;
}

bool KERInitialise(void) {
    const uint32_t internal = MALLOC_CAP_INTERNAL | MALLOC_CAP_8BIT;
    if (!_GetAt(KER_CODE,KER_CODE_SIZE + 2 * KER_HALF)) return false;
    codeMemory = (uint32_t *)KER_CODE;oldMemory = (uint32_t *)KER_OLD;
    newMemory = heap_caps_aligned_calloc(LINE,1,KER_NEW_SIZE,internal);
    threadMemory = heap_caps_aligned_calloc(LINE,1,KER_THREAD_SIZE,internal);
    stackMemory = heap_caps_aligned_calloc(LINE,1,KER_STACK_SIZE,internal);
    cards = heap_caps_calloc(1,CARDS,internal);
    if (newMemory == NULL || threadMemory == NULL || stackMemory == NULL || cards == NULL) return false;
    newBase = (uint32_t)newMemory;threadBase = (uint32_t)threadMemory;stackBase = (uint32_t)stackMemory;cardsBase = (uint32_t)cards;
    return true;
}

static void _LispTask(void *unused) {
    x = threadMemory + REGISTERS / 4;pc = x;
    stackTop = ((uint32_t)__builtin_frame_address(0) - 256) & ~15u;                 // Below this function's
    for (uint32_t i = 0;i < KERNEL_COUNT;i++) threadMemory[THREAD_KERNEL + i] = (uint32_t)_KernelCalls + 8 * i;
    threadMemory[0] = stackLimit = stackBase + KERNEL_STACK + 4096;                 // An interrupt needs some of what is left
    x[32] = stackBase + KERNEL_STACK - 16;                                          // The kernel's sp
    x[0] = _FirstRegisters(0);
    _FirstThread();
    _KernelEnter(threadMemory,0);
}

void KERStart(void) {
    static StaticTask_t memory;
    if (task != NULL) vTaskDelete(task);
    isRunning = true;
    task = xTaskCreateStaticPinnedToCore(_LispTask,"lisp",KER_STACK_SIZE,NULL,LISP_PRIORITY,(StackType_t *)stackMemory,&memory,LISP_CORE);
}

/**
 * @brief      Lisp has a task of its own, so this only gives another of its threads a turn, every 10ms.
 */
bool KERUpdate(uint64_t count) {
    static uint32_t last = 0;
    if (_Now() - last >= 10) { last = _Now();threadMemory[0] = UINT32_MAX; }
    return isRunning;
}

int KERRun(void) {
    waiting = xTaskGetCurrentTaskHandle();
    KERStart();
    ulTaskNotifyTake(pdTRUE,portMAX_DELAY);
    waiting = NULL;
    return ended;
}

#endif

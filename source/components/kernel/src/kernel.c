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
#include "kernel_module.h"
#include "riscv_module.h"

enum { RA = 1,SP = 2,T0 = 5,T1 = 6,T2 = 7,S0 = 8,S1 = 9,A0 = 10,A1 = 11,A4 = 14,A5 = 15,A7 = 17,S2 = 18,S3 = 19,S4 = 20,S5 = 21 };
static uint32_t *x;                                                                 // The registers
static uint32_t *pc;                                                                // Where to go on from. Set it to go somewhere else

// *******************************************************************************************
//
//                                          Memory
//
// *******************************************************************************************

#define NEW_BASE            (0x4FF40000u)                                           // Where the PC pretends that they are
#define THREAD_BASE         (0x4FF80000u)
#define CARDS_BASE          (0x4FF90000u)

#define CARD_BITS           (10)
#define CARDS               ((2 * KER_HALF) >> CARD_BITS)
#define NO_START            (0xFFFF)
#define FORWARD             (31u << 3 | 6)

typedef enum { T_SYMBOL,T_FUNCTION,T_VECTOR,T_STRING,T_BYTES,T_WORDS,T_BIGNUM,T_FLOAT,T_STRUCTURE,T_ARRAY } TYPE;

static uint32_t *codeMemory,*oldMemory,*newMemory,*threadMemory;
static uint8_t *cards;
static uint16_t starts[CARDS];                                                      // The first object that starts in each card, as an offset
static uint32_t half;                                                               // Address of the half of the old objects in use
static uint32_t oldNext;                                                            // The next free address in it
static uint32_t codeEnd;
static uint32_t root;
static bool isAlways = false;

static inline bool _IsNew(uint32_t a) { return a - NEW_BASE < KER_NEW_SIZE; }
static inline bool _IsOld(uint32_t a) { return a - half < KER_HALF; }

/**
 * @brief      Where an address is on this machine
 */
static inline uint32_t *_At(uint32_t a) {
    if (_IsNew(a)) return newMemory + ((a - NEW_BASE) >> 2);
    if (a - KER_OLD < 2 * KER_HALF) return oldMemory + ((a - KER_OLD) >> 2);
    if (a - THREAD_BASE < KER_STACK_SIZE) return threadMemory + ((a - THREAD_BASE) >> 2);
    if (a - KER_CODE < KER_CODE_SIZE) return codeMemory + ((a - KER_CODE) >> 2);
    printf("The kernel was given a bad address, %08X\n",a);
    abort();
}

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
static CATCH catches[MAX_CATCHES];
static BINDING bindings[MAX_BINDINGS];
static uint32_t catchCount = 0,bindingCount = 0;

static void _Roots(void) {
    _CopyWords(x + A0,4);
    x[S0] = _Copy(x[S0]);
    _CopyWords(_At(x[SP]),(THREAD_BASE + KER_STACK_SIZE - x[SP]) / 4);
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
    root = _Copy(root);
}

static void _Fatal(const char *text) { printf("%s\n",text);exit(3); }

static void _FullCollection(void) {
    from = half;
    half = (half == KER_OLD) ? KER_OLD + KER_HALF : KER_OLD;
    oldNext = half;
    memset(starts,0xFF,sizeof(starts));
    _Roots();
    for (uint32_t scan = half;scan < oldNext;) { const uint32_t to = oldNext;_Scan(scan,to);scan = to; }
    from = 0;
    memset(cards,1,CARDS);
    x[S3] = NEW_BASE;
}

/**
 * @brief      Empty the new objects' memory. Everything still used becomes old.
 */
static void _Collect(void) {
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
    x[S3] = NEW_BASE;
    memset(newMemory,0xCD,KER_NEW_SIZE);                                            // So that anything missed is noticed
}

/**
 * @brief      Make an object, or a cons if the header is 0. Its contents are for the caller to fill in.
 *
 * @return     The address of its first word
 */
static uint32_t _Allocate(uint32_t bytes) {
    if (bytes > KER_NEW_SIZE / 4) {
        if (half + KER_HALF - oldNext < bytes + 2 * KER_NEW_SIZE) _FullCollection();
        if (half + KER_HALF - oldNext < bytes + 2 * KER_NEW_SIZE) _Fatal("There is no memory left");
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
    } else if (v & 1) printf("%d",(int32_t)v >> 1);
    else if (v == KER_NIL) printf("NIL");
    else printf("<%08X>",v);
}

/**
 * @brief      Say what went wrong and where, and stop. It becomes a call of the debugger later on.
 */
static void _Error(const char *what,uint32_t v) {
    printf("Error : %s ",what);_Name(v);
    printf(", in ");
    uint32_t f = _At(x[S0])[1];
    if ((f & 7) == 4 && _Type(*_At(f - 4)) == T_FUNCTION) f = _At(f)[1];            // A closure's is in the function that it was made from
    _Name(f);printf("\n");
    exit(2);
}

static void _KAllocate(void) {
    const uint32_t bytes = x[T0];
    x[S3] -= bytes;                                                                 // It has been added already, and didn't fit
    _Collect();
    x[A5] = x[S3];
    x[S3] += bytes;
}

static void _KArguments(void) { x[S0] = x[T0];_Error("wrong number of arguments,",(x[A7] << 1) | 1); }
static void _KPoll(void) { if (x[SP] < threadMemory[0]) _Error("the stack is full, at",(x[SP] << 1) | 1); }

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

static void _KTypeError(void) { printf("wanted a ");_Name(x[A1]);printf(". ");_Error("wrong type :",x[A0]); }
static void _KUnbound(void) { _Error("no value :",x[A0]); }

/**
 * @brief      Everything else, which is called as (%service number a b c)
 */
static bool isEnded = false;

static void _KService(void) {
    const uint32_t *a = x + A1;
    switch ((int32_t)x[A0] >> 1) {
        case 0:
            isEnded = true;*pc = 0;return;
        case 1:
            putchar((int32_t)a[0] >> 1);break;
        case 2: {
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
        default:
            _Error("no such service,",x[A0]);
    }
}

static void (* const kernel[])(void) = {
    _KAllocate,_KArguments,_KPoll,_KCatch,_KUncatch,_KThrow,_KRethrow,_KBind,_KUnbind,_KRest,_KTypeError,_KUnbound,_KService
};
#define KERNEL_COUNT        (sizeof(kernel) / sizeof(kernel[0]))
#define THREAD_KERNEL       (80 / 4)

// *******************************************************************************************
//
//                                          Running it
//
// *******************************************************************************************

void KERCollectAlways(bool always) { isAlways = always; }

bool KERLoadWorld(const char *name) {
    KERWORLD w;
    FILE *f = fopen(name,"rb");
    if (f == NULL) return false;
    bool isOkay = fread(&w,sizeof(w),1,f) == 1 && memcmp(w.name,KER_NAME,8) == 0 && w.version == KER_VERSION &&
                  w.codeSize <= KER_CODE_SIZE && w.oldSize <= KER_HALF;
    isOkay = isOkay && fread(codeMemory,1,w.codeSize,f) == w.codeSize && fread(oldMemory,1,w.oldSize,f) == w.oldSize;
    fclose(f);
    if (!isOkay) return false;
    codeEnd = KER_CODE + w.codeSize;half = KER_OLD;oldNext = KER_OLD + w.oldSize;root = w.root;
    memset(cards,1,CARDS);
    memset(starts,0xFF,sizeof(starts));
    for (uint32_t a = KER_OLD;a < oldNext;) { const uint32_t h = *_At(a);_Started(a);a += _IsHeader(h) ? _Bytes(h) : 8; }
    uint32_t *start = &threadMemory[1];
    *start = w.start;
    return true;
}

#ifdef RUNTIME

static RISCV cpu;

bool KERInitialise(void) {
    codeMemory = calloc(1,KER_CODE_SIZE + RV_SPARE);oldMemory = calloc(1,2 * KER_HALF + RV_SPARE);
    newMemory = calloc(1,KER_NEW_SIZE + RV_SPARE);threadMemory = calloc(1,KER_STACK_SIZE + CARDS + RV_SPARE);
    if (codeMemory == NULL || oldMemory == NULL || newMemory == NULL || threadMemory == NULL) return false;
    cards = (uint8_t *)threadMemory + KER_STACK_SIZE;
    return RVAddMemory(KER_CODE,KER_CODE_SIZE,codeMemory) && RVAddMemory(NEW_BASE,KER_NEW_SIZE,newMemory) &&
           RVAddMemory(THREAD_BASE,KER_STACK_SIZE + CARDS,threadMemory) && RVAddMemory(KER_OLD,2 * KER_HALF,oldMemory);
}

int KERRun(void) {
    RVReset(&cpu);
    x = cpu.x;pc = &cpu.pc;
    const uint32_t start = threadMemory[1];
    for (int i = A0;i < A0 + 4;i++) x[i] = KER_NIL;
    for (int i = 0;i < 16;i++) threadMemory[4 + i] = KER_NIL;
    for (uint32_t i = 0;i < KERNEL_COUNT;i++) threadMemory[THREAD_KERNEL + i] = 16 + 4 * i; // Not 0, which is the end
    threadMemory[0] = THREAD_BASE + 1024 + 2048;                                    // The stack's limit, with some to spare
    x[SP] = THREAD_BASE + KER_STACK_SIZE;x[S1] = THREAD_BASE;x[S2] = KER_NIL;
    x[S3] = NEW_BASE;x[S4] = NEW_BASE + (isAlways ? 0 : KER_NEW_SIZE);x[S5] = CARDS_BASE;
    x[T0] = x[S0] = start;x[A7] = 0;x[RA] = 0;cpu.pc = *_At(start);
    while (true) {
        const RVSTOP why = RVRun(&cpu,UINT64_MAX);
        if (why != RV_KERNEL) {
            printf("The processor stopped (%d) at %08X, address %08X, ra %08X\n",why,cpu.pc,cpu.badAddress,x[RA]);
            _Error("stopped",1);
        }
        const uint32_t n = (cpu.pc - 16) / 4;
        if (cpu.pc == 0) return isEnded ? (int32_t)x[A1] >> 1 : 0;
        if (n >= KERNEL_COUNT) _Error("no such kernel call,",n * 2 + 1);
        cpu.pc = x[RA];
        kernel[n]();
        x[0] = 0;
    }
}

#endif

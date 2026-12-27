// *******************************************************************************************
// *******************************************************************************************
//
//      Name :      riscv.c
//      Purpose :   A RISC-V processor in software, RV32IMAFC.
//      Date :      27th December 2026
//      Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
//
// *******************************************************************************************
// *******************************************************************************************
//
//      A 16 bit instruction is turned into the 32 bit one that it stands for, from a table made when it
//      starts. So there is only one of each to do.
//
//      The PC's own floating point does the sums, and its flags are used as the processor's. They differ
//      in what NaN comes out, which is put right, and in "round to nearest, ties away", which the PC
//      hasn't got : _TiesAway() mends the result of "ties to even".
//
//      Addresses needn't be aligned, as on the board.
//

#ifdef RUNTIME

#include <string.h>
#include <stdlib.h>
#include <math.h>
#include <fenv.h>
#include "riscv_module.h"

typedef struct { uint32_t address,size;uint8_t *block; } MEMORY;
static MEMORY memory[4];
static int memories = 0;
static uint32_t *expanded = NULL;                                                   // What each 16 bit instruction stands for, 0 if nothing

#define NAN_BITS            (0x7FC00000)
#define NO_RESERVATION      (1)

bool RVAddMemory(uint32_t address,uint32_t size,void *block) {
    if (memories == 4) return false;
    memory[memories++] = (MEMORY){ address,size,block };
    return true;
}

static inline uint8_t *_At(uint32_t address,uint32_t size) {
    for (int i = 0;i < memories;i++) {
        const uint32_t offset = address - memory[i].address;
        if (offset < memory[i].size && memory[i].size - offset >= size) return memory[i].block + offset;
    }
    return NULL;
}

void *RVAddress(uint32_t address,uint32_t size) { return _At(address,size); }

// *******************************************************************************************
//
//                                  The 16 bit instructions
//
// *******************************************************************************************

#define BITS(v,from,count)  (((v) >> (from)) & ((1u << (count)) - 1))
#define SIGNED(v,bits)      ((int32_t)((uint32_t)(v) << (32 - (bits))) >> (32 - (bits)))

static uint32_t _R(int f7,int rs2,int rs1,int f3,int rd) { return (uint32_t)f7 << 25 | rs2 << 20 | rs1 << 15 | f3 << 12 | rd << 7 | 0x33; }
static uint32_t _I(int32_t imm,int rs1,int f3,int rd,int op) { return (uint32_t)imm << 20 | rs1 << 15 | f3 << 12 | rd << 7 | op; }
static uint32_t _S(int32_t imm,int rs2,int rs1,int f3,int op) { return BITS(imm,5,7) << 25 | rs2 << 20 | rs1 << 15 | f3 << 12 | BITS(imm,0,5) << 7 | op; }
static uint32_t _B(int32_t imm,int rs1,int f3) {
    return BITS(imm,12,1) << 31 | BITS(imm,5,6) << 25 | rs1 << 15 | f3 << 12 | BITS(imm,1,4) << 8 | BITS(imm,11,1) << 7 | 0x63;
}
static uint32_t _J(int32_t imm,int rd) {
    return BITS(imm,20,1) << 31 | BITS(imm,1,10) << 21 | BITS(imm,11,1) << 20 | BITS(imm,12,8) << 12 | rd << 7 | 0x6F;
}

static uint32_t _Expand(uint32_t c) {
    const int rd = BITS(c,7,5),rs2 = BITS(c,2,5),low = BITS(c,2,3) + 8,high = BITS(c,7,3) + 8;
    const int32_t imm6 = SIGNED(BITS(c,12,1) << 5 | rs2,6);
    const int32_t word = BITS(c,10,3) << 3 | BITS(c,6,1) << 2 | BITS(c,5,1) << 6;
    const int32_t jump = SIGNED(BITS(c,12,1) << 11 | BITS(c,11,1) << 4 | BITS(c,9,2) << 8 | BITS(c,8,1) << 10 | BITS(c,7,1) << 6 |
                                BITS(c,6,1) << 7 | BITS(c,3,3) << 1 | BITS(c,2,1) << 5,12);
    const int32_t branch = SIGNED(BITS(c,12,1) << 8 | BITS(c,10,2) << 3 | BITS(c,5,2) << 6 | BITS(c,3,2) << 1 | BITS(c,2,1) << 5,9);
    const int32_t loadSP = BITS(c,12,1) << 5 | BITS(c,4,3) << 2 | BITS(c,2,2) << 6,storeSP = BITS(c,9,4) << 2 | BITS(c,7,2) << 6;
    switch ((c & 3) << 3 | c >> 13) {
        case 000: {
            const int32_t imm = BITS(c,11,2) << 4 | BITS(c,7,4) << 6 | BITS(c,6,1) << 2 | BITS(c,5,1) << 3;
            return (imm == 0) ? 0 : _I(imm,2,0,low,0x13);
        }
        case 002:   return _I(word,high,2,low,0x03);
        case 003:   return _I(word,high,2,low,0x07);
        case 006:   return _S(word,low,high,2,0x23);
        case 007:   return _S(word,low,high,2,0x27);
        case 010:   return _I(imm6,rd,0,rd,0x13);
        case 011:   return _J(jump,1);
        case 012:   return _I(imm6,0,0,rd,0x13);
        case 013:
            if (rd == 2) {
                const int32_t imm = SIGNED(BITS(c,12,1) << 9 | BITS(c,6,1) << 4 | BITS(c,5,1) << 6 | BITS(c,3,2) << 7 | BITS(c,2,1) << 5,10);
                return (imm == 0) ? 0 : _I(imm,2,0,2,0x13);
            }
            return (imm6 == 0) ? 0 : (uint32_t)imm6 << 12 | rd << 7 | 0x37;
        case 014:
            switch (BITS(c,10,2)) {
                case 0:     return (c & 0x1000) ? 0 : _I(rs2,high,5,high,0x13);
                case 1:     return (c & 0x1000) ? 0 : _I(0x400 | rs2,high,5,high,0x13);
                case 2:     return _I(imm6,high,7,high,0x13);
            }
            if (c & 0x1000) return 0;
            switch (BITS(c,5,2)) {
                case 0:     return _R(0x20,low,high,0,high);
                case 1:     return _R(0,low,high,4,high);
                case 2:     return _R(0,low,high,6,high);
                default:    return _R(0,low,high,7,high);
            }
        case 015:   return _J(jump,0);
        case 016:   return _B(branch,high,0);
        case 017:   return _B(branch,high,1);
        case 020:   return (c & 0x1000) ? 0 : _I(rs2,rd,1,rd,0x13);
        case 022:   return (rd == 0) ? 0 : _I(loadSP,2,2,rd,0x03);
        case 023:   return _I(loadSP,2,2,rd,0x07);
        case 024:
            if ((c & 0x1000) == 0) return (rs2 != 0) ? _R(0,rs2,0,0,rd) : (rd == 0) ? 0 : _I(0,rd,0,0,0x67);
            if (rs2 != 0) return _R(0,rs2,rd,0,rd);
            return (rd == 0) ? 0x00100073 : _I(0,rd,0,1,0x67);
        case 026:   return _S(storeSP,rs2,2,2,0x23);
        case 027:   return _S(storeSP,rs2,2,2,0x27);
    }
    return 0;
}

static void _SetFlags(int f);

void RVReset(RISCV *r) {
    memset(r,0,sizeof(RISCV));
    r->reserved = NO_RESERVATION;
    _SetFlags(0);
    if (expanded != NULL) return;
    expanded = malloc(65536 * sizeof(uint32_t));
    for (int c = 0;c < 65536;c++) expanded[c] = ((c & 3) == 3) ? 0 : _Expand(c);
}

// *******************************************************************************************
//
//                                      Floating point
//
// *******************************************************************************************

static inline float _Float(uint32_t bits) { float f;memcpy(&f,&bits,4);return f; }
static inline uint32_t _Bits(float f) { uint32_t b;memcpy(&b,&f,4);return (f != f) ? NAN_BITS : b; }
static inline bool _IsNaN(uint32_t b) { return (b & 0x7FFFFFFF) > 0x7F800000; }
static inline bool _IsSignalling(uint32_t b) { return _IsNaN(b) && (b & 0x00400000) == 0; }

static int _GetFlags(void) {
    const int e = fetestexcept(FE_ALL_EXCEPT);
    return ((e & FE_INEXACT) ? 1 : 0) | ((e & FE_UNDERFLOW) ? 2 : 0) | ((e & FE_OVERFLOW) ? 4 : 0) |
           ((e & FE_DIVBYZERO) ? 8 : 0) | ((e & FE_INVALID) ? 16 : 0);
}
static void _SetFlags(int f) {
    feclearexcept(FE_ALL_EXCEPT);
    feraiseexcept(((f & 2) ? FE_UNDERFLOW : 0) | ((f & 4) ? FE_OVERFLOW : 0) | ((f & 8) ? FE_DIVBYZERO : 0) | ((f & 16) ? FE_INVALID : 0));
    if (f & 1) feraiseexcept(FE_INEXACT); else feclearexcept(FE_INEXACT);           // (Raising the others can raise it.)
}

static void _Rounding(int mode) {
    static const int modes[] = { FE_TONEAREST,FE_TOWARDZERO,FE_DOWNWARD,FE_UPWARD,FE_TONEAREST };
    fesetround(modes[mode]);
}

#define TIES_AWAY           (4)

/**
 * @brief      Mend a result that was rounded to the nearest, ties to even, so that ties go away from 0.
 *
 *             The exact answer of a tie always fits in a double. So if the sum isn't exact as a double
 *             there was no tie, and if it is then the two floats either side can be compared with it.
 */
static float _TiesAway(float result,int what,double p,double q,double s) {
    fexcept_t flags;
    fegetexceptflag(&flags,FE_ALL_EXCEPT);
    feclearexcept(FE_ALL_EXCEPT);
    volatile double a = p,b = q,c = s,exact;
    switch (what) {
        case '+':   exact = a + b;break;
        case '-':   exact = a - b;break;
        case '*':   exact = a * b;break;
        case '/':   exact = a / b;break;
        case 'r':   exact = sqrt(a);break;
        case 'm':   exact = a * b;exact = exact + c;break;
        default:    exact = a;break;
    }
    const bool isExact = !fetestexcept(FE_INEXACT);
    if (isExact && isfinite(result) && fabs(result) < fabs(exact)) {
        const float other = nextafterf(result,copysignf(INFINITY,exact));
        if ((double)other - exact == exact - (double)result) result = other;
    }
    fesetexceptflag(&flags,FE_ALL_EXCEPT);
    return result;
}

/**
 * @brief      A float to an integer : out of range is the nearest there is, and not a number is the biggest.
 */
static uint32_t _ToInteger(uint32_t bits,int mode,bool isUnsigned) {
    const double least = isUnsigned ? 0.0 : -2147483648.0,most = isUnsigned ? 4294967295.0 : 2147483647.0;
    const double d = _Float(bits);
    if (_IsNaN(bits)) { feraiseexcept(FE_INVALID);return isUnsigned ? 0xFFFFFFFF : 0x7FFFFFFF; }
    const double t = (mode == 1) ? trunc(d) : (mode == 2) ? floor(d) : (mode == 3) ? ceil(d) : (mode == 4) ? round(d) :
                     (fabs(d - trunc(d)) == 0.5) ? 2 * round(d / 2) : round(d);
    if (t < least || t > most) {
        feraiseexcept(FE_INVALID);
        return (t < least) ? (uint32_t)(isUnsigned ? 0 : 0x80000000) : (uint32_t)(isUnsigned ? 0xFFFFFFFF : 0x7FFFFFFF);
    }
    if (t != d) feraiseexcept(FE_INEXACT);
    return isUnsigned ? (uint32_t)t : (uint32_t)(int32_t)t;
}

static uint32_t _Smaller(uint32_t a,uint32_t b,bool larger) {
    if (_IsSignalling(a) || _IsSignalling(b)) feraiseexcept(FE_INVALID);
    if (_IsNaN(a)) return _IsNaN(b) ? NAN_BITS : b;
    if (_IsNaN(b)) return a;
    if (((a | b) & 0x7FFFFFFF) == 0) return larger ? (a & b) : (a | b);
    return ((_Float(a) < _Float(b)) != larger) ? a : b;
}

static uint32_t _Class(uint32_t b) {
    const bool isMinus = b >> 31;
    const uint32_t exponent = BITS(b,23,8),part = BITS(b,0,23);
    if (_IsNaN(b)) return _IsSignalling(b) ? 0x100 : 0x200;
    if (exponent == 255) return isMinus ? 0x001 : 0x080;
    if (exponent != 0) return isMinus ? 0x002 : 0x040;
    if (part != 0) return isMinus ? 0x004 : 0x020;
    return isMinus ? 0x008 : 0x010;
}

/**
 * @brief      The floating point instructions, but for loads and stores.
 *
 * @return     false if there is no such instruction
 */
static bool _DoFloat(RISCV *r,uint32_t i) {
    const int op = BITS(i,2,5),rd = BITS(i,7,5),f3 = BITS(i,12,3),f7 = BITS(i,25,7),rs2 = BITS(i,20,5);
    const uint32_t a = r->f[BITS(i,15,5)],b = r->f[rs2],x = r->x[BITS(i,15,5)];
    const int mode = (f3 == 7) ? (int)r->roundingMode : f3;
    volatile float p = _Float(a),q = _Float(b),result;                              // (volatile, or the compiler does it before the rounding is set)
    if (op != 0x14) {                                                               // fmadd, fmsub, fnmsub, fnmadd
        if ((f7 & 3) != 0 || mode > 4) return false;
        const uint32_t third = r->f[BITS(i,27,5)];
        volatile float s = _Float(third);
        if ((isinf(p) && q == 0) || (isinf(q) && p == 0)) feraiseexcept(FE_INVALID);
        if (mode != 0) _Rounding(mode);
        result = fmaf((op & 2) ? -p : p,q,(op == 0x11 || op == 0x13) ? -s : s);
        if (mode != 0) _Rounding(0);
        if (mode == TIES_AWAY) result = _TiesAway(result,'m',(op & 2) ? -p : p,q,(op == 0x11 || op == 0x13) ? -s : s);
        r->f[rd] = _Bits(result);
        return true;
    }
    switch (f7) {
        case 0x00: case 0x04: case 0x08: case 0x0C: case 0x2C:
            if (mode > 4 || (f7 == 0x2C && rs2 != 0)) return false;
            if (mode != 0) _Rounding(mode);
            switch (f7) {
                case 0x00:  result = p + q;break;
                case 0x04:  result = p - q;break;
                case 0x08:  result = p * q;break;
                case 0x0C:  result = p / q;break;
                default:    result = sqrtf(p);break;
            }
            if (mode != 0) _Rounding(0);
            if (mode == TIES_AWAY) result = _TiesAway(result,(f7 == 0x2C) ? 'r' : "+-*/"[f7 >> 2],p,q,0);
            r->f[rd] = _Bits(result);
            return true;
        case 0x10:
            if (f3 > 2) return false;
            r->f[rd] = (a & 0x7FFFFFFF) | (((f3 == 0) ? b : (f3 == 1) ? ~b : a ^ b) & 0x80000000);
            return true;
        case 0x14:
            if (f3 > 1) return false;
            r->f[rd] = _Smaller(a,b,f3 == 1);
            return true;
        case 0x50: {
            const bool isNaN = _IsNaN(a) || _IsNaN(b);
            if (f3 > 2) return false;
            if (isNaN && (f3 != 2 || _IsSignalling(a) || _IsSignalling(b))) feraiseexcept(FE_INVALID);
            r->x[rd] = isNaN ? 0 : (f3 == 2) ? p == q : (f3 == 1) ? p < q : p <= q;
            return true;
        }
        case 0x60:
            if (rs2 > 1 || mode > 4) return false;
            r->x[rd] = _ToInteger(a,mode,rs2 == 1);
            return true;
        case 0x68:
            if (rs2 > 1 || mode > 4) return false;
            if (mode != 0) _Rounding(mode);
            if (rs2 == 1) { volatile uint32_t v = x;result = v; } else { volatile int32_t v = x;result = v; }
            if (mode != 0) _Rounding(0);
            if (mode == TIES_AWAY) result = _TiesAway(result,0,(rs2 == 1) ? (double)x : (double)(int32_t)x,0,0);
            r->f[rd] = _Bits(result);
            return true;
        case 0x70:
            if (rs2 != 0 || f3 > 1) return false;
            r->x[rd] = (f3 == 0) ? a : _Class(a);
            return true;
        case 0x78:
            if (rs2 != 0 || f3 != 0) return false;
            r->f[rd] = x;
            return true;
    }
    return false;
}

// *******************************************************************************************
//
//                                      Everything else
//
// *******************************************************************************************

static bool _ReadControl(RISCV *r,int n,uint64_t count,uint32_t *value) {
    switch (n) {
        case 0x001: *value = _GetFlags();return true;
        case 0x002: *value = r->roundingMode;return true;
        case 0x003: *value = r->roundingMode << 5 | _GetFlags();return true;
        case 0xC00: case 0xC01: case 0xC02: *value = count;return true;
        case 0xC80: case 0xC81: case 0xC82: *value = count >> 32;return true;
        case 0xF14: *value = 0;return true;
    }
    return false;
}

static bool _WriteControl(RISCV *r,int n,uint32_t value) {
    if (n < 1 || n > 3) return false;
    if (n != 2) _SetFlags(value & 31);
    if (n != 1) r->roundingMode = (n == 3) ? BITS(value,5,3) : value & 7;
    return true;
}

static uint32_t _Combine(int what,uint32_t m,uint32_t v) {
    switch (what) {
        case 0x00:  return m + v;
        case 0x01:  return v;
        case 0x04:  return m ^ v;
        case 0x08:  return m | v;
        case 0x0C:  return m & v;
        case 0x10:  return ((int32_t)m < (int32_t)v) ? m : v;
        case 0x14:  return ((int32_t)m > (int32_t)v) ? m : v;
        case 0x18:  return (m < v) ? m : v;
        default:    return (m > v) ? m : v;
    }
}

static inline uint32_t _Multiply(int f3,uint32_t a,uint32_t b) {
    switch (f3) {
        case 0:     return a * b;
        case 1:     return (uint64_t)((int64_t)(int32_t)a * (int32_t)b) >> 32;
        case 2:     return (uint64_t)((int64_t)(int32_t)a * (int64_t)(uint64_t)b) >> 32;
        case 3:     return ((uint64_t)a * b) >> 32;
        case 4:     return (b == 0) ? 0xFFFFFFFF : (a == 0x80000000 && b == 0xFFFFFFFF) ? a : (uint32_t)((int32_t)a / (int32_t)b);
        case 5:     return (b == 0) ? 0xFFFFFFFF : a / b;
        case 6:     return (b == 0) ? a : (a == 0x80000000 && b == 0xFFFFFFFF) ? 0 : (uint32_t)((int32_t)a % (int32_t)b);
        default:    return (b == 0) ? a : a % b;
    }
}

#define STOP(why)           { r->pc = pc;r->count += done;return why; }
#define FIND(p,address,size) const uint32_t where = address;uint8_t *p = _At(where,size);if (p == NULL) { r->badAddress = where;STOP(RV_BADADDRESS); }

RVSTOP RVRun(RISCV *r,uint64_t limit) {
    uint32_t *x = r->x,pc = r->pc;
    uint64_t done = 0;
    MEMORY code = { 0,0,NULL };                                                     // The block that pc is in
    for (;done < limit;done++) {
        x[0] = 0;
        uint32_t i,length = 4;
        if (pc - code.address >= code.size) {
            if (pc < RV_KERNEL_TOP) STOP(RV_KERNEL);
            code.size = 0;
            for (int m = 0;m < memories;m++) if (pc - memory[m].address < memory[m].size) code = memory[m];
            if (code.size == 0) { r->badAddress = pc;STOP(RV_BADADDRESS); }
        }
        memcpy(&i,code.block + (pc - code.address),4);
        if ((i & 3) != 3) {
            i = expanded[i & 0xFFFF];length = 2;
            if (i == 0) STOP(RV_ILLEGAL);
        }
        const int rd = BITS(i,7,5),f3 = BITS(i,12,3);
        const uint32_t a = x[BITS(i,15,5)],b = x[BITS(i,20,5)];
        const int32_t immI = (int32_t)i >> 20;
        #define immS        ((int32_t)((i & 0xFE000000) | BITS(i,7,5) << 20) >> 20)
        uint32_t next = pc + length;
        switch (BITS(i,2,5)) {
            case 0x00: {                                                            // Load
                static const uint8_t sizes[] = { 1,2,4,0,1,2,0,0 };
                if (sizes[f3] == 0) STOP(RV_ILLEGAL);
                FIND(p,a + immI,sizes[f3]);
                uint32_t v = 0;
                memcpy(&v,p,sizes[f3]);
                x[rd] = (f3 == 0) ? (uint32_t)(int8_t)v : (f3 == 1) ? (uint32_t)(int16_t)v : v;
                break;
            }
            case 0x01: {                                                            // Load a float
                if (f3 != 2) STOP(RV_ILLEGAL);
                FIND(p,a + immI,4);
                memcpy(&r->f[rd],p,4);
                break;
            }
            case 0x03: break;                                                       // fence and fence.i : nothing is kept that they would clear
            case 0x04:                                                              // With a constant
                switch (f3) {
                    case 0: x[rd] = a + immI;break;
                    case 1: if (i >> 25) STOP(RV_ILLEGAL);
                            x[rd] = a << (immI & 31);break;
                    case 2: x[rd] = (int32_t)a < immI;break;
                    case 3: x[rd] = a < (uint32_t)immI;break;
                    case 4: x[rd] = a ^ immI;break;
                    case 5: if ((i >> 25 & ~0x20u) != 0) STOP(RV_ILLEGAL);
                            x[rd] = (i >> 30) ? (uint32_t)((int32_t)a >> (immI & 31)) : a >> (immI & 31);break;
                    case 6: x[rd] = a | immI;break;
                    case 7: x[rd] = a & immI;break;
                }
                break;
            case 0x05: x[rd] = pc + (i & 0xFFFFF000);break;                         // auipc
            case 0x08: {                                                            // Store
                if (f3 > 2) STOP(RV_ILLEGAL);
                FIND(p,a + immS,1u << f3);
                memcpy(p,&b,1u << f3);
                break;
            }
            case 0x09: {                                                            // Store a float
                if (f3 != 2) STOP(RV_ILLEGAL);
                FIND(p,a + immS,4);
                memcpy(p,&r->f[BITS(i,20,5)],4);
                break;
            }
            case 0x0B: {                                                            // Atomic
                const int what = i >> 27;
                static const uint32_t possible = 0x1F | 1u << 8 | 1u << 12 | 1u << 16 | 1u << 20 | 1u << 24 | 1u << 28;
                if (f3 != 2 || (possible >> what & 1) == 0) STOP(RV_ILLEGAL);
                FIND(p,a,4);
                uint32_t m;
                memcpy(&m,p,4);
                if (what == 2) {
                    r->reserved = a;x[rd] = m;
                } else if (what == 3) {
                    const bool works = r->reserved == a;
                    if (works) memcpy(p,&b,4);
                    x[rd] = !works;r->reserved = NO_RESERVATION;
                } else {
                    const uint32_t v = _Combine(what,m,b);
                    memcpy(p,&v,4);
                    x[rd] = m;
                }
                break;
            }
            case 0x0C:                                                              // With a register
                if (i >> 25 == 1) { x[rd] = _Multiply(f3,a,b);break; }
                if ((i >> 25 & ~0x20u) != 0 || (i >> 30 != 0 && f3 != 0 && f3 != 5)) STOP(RV_ILLEGAL);
                switch (f3) {
                    case 0: x[rd] = (i >> 30) ? a - b : a + b;break;
                    case 1: x[rd] = a << (b & 31);break;
                    case 2: x[rd] = (int32_t)a < (int32_t)b;break;
                    case 3: x[rd] = a < b;break;
                    case 4: x[rd] = a ^ b;break;
                    case 5: x[rd] = (i >> 30) ? (uint32_t)((int32_t)a >> (b & 31)) : a >> (b & 31);break;
                    case 6: x[rd] = a | b;break;
                    case 7: x[rd] = a & b;break;
                }
                break;
            case 0x0D: x[rd] = i & 0xFFFFF000;break;                                // lui
            case 0x10: case 0x11: case 0x12: case 0x13: case 0x14:
                if (!_DoFloat(r,i)) STOP(RV_ILLEGAL);
                break;
            case 0x18: {                                                            // Branch
                bool goes;
                switch (f3) {
                    case 0: goes = a == b;break;
                    case 1: goes = a != b;break;
                    case 4: goes = (int32_t)a < (int32_t)b;break;
                    case 5: goes = (int32_t)a >= (int32_t)b;break;
                    case 6: goes = a < b;break;
                    case 7: goes = a >= b;break;
                    default: STOP(RV_ILLEGAL);
                }
                if (goes) next = pc + SIGNED(BITS(i,31,1) << 12 | BITS(i,7,1) << 11 | BITS(i,25,6) << 5 | BITS(i,8,4) << 1,13);
                break;
            }
            case 0x19:
                if (f3 != 0) STOP(RV_ILLEGAL);
                x[rd] = next;next = (a + immI) & ~1u;
                break;
            case 0x1B:
                x[rd] = next;
                next = pc + SIGNED(BITS(i,31,1) << 20 | BITS(i,12,8) << 12 | BITS(i,20,1) << 11 | BITS(i,21,10) << 1,21);
                break;
            case 0x1C: {
                if (i == 0x00000073) { pc = next;done++;STOP(RV_ECALL); }
                if (i == 0x00100073) STOP(RV_EBREAK);
                const uint32_t v = (f3 & 4) ? BITS(i,15,5) : a;
                const int n = BITS(i,20,12);
                uint32_t old;
                if ((f3 & 3) == 0 || !_ReadControl(r,n,r->count + done,&old)) STOP(RV_ILLEGAL);
                const uint32_t new = ((f3 & 3) == 1) ? v : ((f3 & 3) == 2) ? old | v : old & ~v;
                if (((f3 & 3) == 1 || BITS(i,15,5) != 0) && !_WriteControl(r,n,new)) STOP(RV_ILLEGAL);
                x[rd] = old;
                break;
            }
            default: STOP(RV_ILLEGAL);
        }
        pc = next;
    }
    x[0] = 0;
    STOP(RV_LIMIT);
}

#endif

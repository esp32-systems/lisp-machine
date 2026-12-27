# *******************************************************************************************
#
#       Name :      ties.py
#       Purpose :   Checks "round to nearest, ties away" against exact fractions, for make test.
#       Date :      27th December 2026
#       Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
#
# *******************************************************************************************

import ctypes,random,struct,sys
from fractions import Fraction as F
L=ctypes.CDLL(sys.argv[1])
class R(ctypes.Structure): _fields_=[("x",ctypes.c_uint32*32),("f",ctypes.c_uint32*32),("rest",ctypes.c_uint32*16)]
mem=ctypes.create_string_buffer(4096+4); L.RVAddMemory(0x48000000,4096,mem)
L.RVRun.argtypes=[ctypes.c_void_p,ctypes.c_uint64]
r=R(); L.RVReset(ctypes.byref(r))
def val(b):
    e=b>>23&255; m=b&0x7fffff; v=F(m if e==0 else m|1<<23)*F(2)**((1 if e==0 else e)-150)
    return -v if b>>31 else v
def rnd(v):            # nearest, ties away, exactly; None if it overflows
    if v==0: return 0
    a=abs(v); e=-149
    n,d=a.numerator,a.denominator; k=n.bit_length()-d.bit_length()
    for g in (k+1,k,k-1):
        if a>=F(2)**g: break
    e=max(g-23,-149); q=a/F(2)**e; m=int(q+F(1,2))
    x=m*F(2)**e
    if x>=F(2)**128: return None
    return x if v>0 else -x
random.seed(1); ops={'+':0,'-':4,'*':8,'/':12}
def num():
    k=random.random(); s=random.getrandbits(1)<<31
    if k<.3: return s|random.getrandbits(5)
    if k<.6: return s|random.randint(120,134)<<23|random.getrandbits(3)<<20
    if k<.9: return s|random.randint(100,150)<<23|random.getrandbits(23)
    return s|random.randint(0,254)<<23|random.getrandbits(23)
bad=n=ties=0
for i in range(60000):
    o=random.choice("+-*/mi"); a,b,c=num(),num(),num()
    if o=='/' and val(b)==0: continue
    if o=='i':
        w=random.getrandbits(32); ins=0x68<<25|10<<15|4<<12|13<<7|0x53; r.x[10]=w; v=F(w-(w>>31<<32))
    elif o=='m': ins=12<<27|11<<20|10<<15|4<<12|13<<7|0x43; v=val(a)*val(b)+val(c)
    else: ins=ops[o]<<25|11<<20|10<<15|4<<12|13<<7|0x53; v={'+':lambda x,y:x+y,'-':lambda x,y:x-y,'*':lambda x,y:x*y,'/':lambda x,y:x/y}[o](val(a),val(b))
    r.f[10],r.f[11],r.f[12]=a,b,c; mem[0:4]=struct.pack("<I",ins); r.rest[0]=0x48000000
    L.RVRun(ctypes.byref(r),1); got=r.f[13]; w=rnd(v); n+=1
    ok=(got&0x7fffffff)==0x7f800000 if w is None else (got&0x7fffffff)<0x7f800000 and val(got)==w
    if not ok:
        bad+=1
        if bad<5: print(o,hex(a),hex(b),hex(c),hex(got),float(w or 0))
print(n,"sums,",bad,"wrong")
sys.exit(bad != 0)

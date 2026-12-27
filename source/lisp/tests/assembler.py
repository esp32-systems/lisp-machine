# *******************************************************************************************
#
#       Name :      assembler.py
#       Purpose :   Assembles random instructions with ours and with GNU's, which must agree. The bytes
#                   are the same without branches. With them, ours are sometimes shorter, so then it is
#                   what they mean that is compared : which instruction each one goes to.
#       Date :      27th December 2026
#       Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
#
# *******************************************************************************************

import os,random,re,subprocess,sys,tempfile
here = os.path.dirname(os.path.abspath(__file__));source = os.path.join(here,"..","..")
tool = os.path.expanduser("~/.platformio/packages/toolchain-riscv32-esp/bin/riscv32-esp-elf-")
random.seed(int(sys.argv[1]) if len(sys.argv) > 1 else 1)
BRANCHES = "branches" in sys.argv
R = "zero ra sp t0 t1 t2 s0 s1 a0 a1 a2 a3 a4 a5 a6 a7 s2 s3 s4 s5 s11 t3 t6".split();G = "s0 s1 a0 a1 a2 a3 a4 a5".split()
F = "ft0 ft7 fs0 fs1 fa0 fa1 fa5".split()
def reg(): return random.choice(G if random.random() < .6 else R)
def imm(bits = 12): b = random.choice([3,6,7,10,bits]);return random.randint(-(1 << (b - 1)),(1 << (b - 1)) - 1)
lisp,gnu = [],[]
COUNT = 6000
for i in range(COUNT):
    lisp.append("l%d" % i);gnu.append("l%d:" % i)
    k = random.randrange(9 if BRANCHES else 7);d,a,b = reg(),reg(),reg()
    if random.random() < .5: a = d
    if k == 0:
        o = random.choice("add sub sll slt sltu xor srl sra or and mul mulh mulhsu mulhu div divu rem remu".split())
        if o == "add" and b == "zero": b = "a0"                                     # Ours is a 16 bit move, GNU's isn't
        lisp.append("(%s %s %s %s)" % (o,d,a,b));gnu.append("%s %s,%s,%s" % (o,d,a,b))
    elif k == 1:
        o = random.choice("addi addi addi slti sltiu xori ori andi andi".split());n = imm()
        if random.random() < .2: a = "sp";n = random.randint(0,300) * 4
        if random.random() < .1: d = a = "sp";n = random.randint(-32,31) * 16
        lisp.append("(%s %s %s %d)" % (o,d,a,n));gnu.append("%s %s,%s,%d" % (o,d,a,n))
    elif k == 2:
        o = random.choice("slli srli srai".split());n = random.randint(1,31)
        lisp.append("(%s %s %s %d)" % (o,d,a,n));gnu.append("%s %s,%s,%d" % (o,d,a,n))
    elif k in (3,4):
        o = random.choice("lb lh lw lw lw lbu lhu flw sb sh sw sw sw fsw".split());n = random.choice([imm(),random.randint(0,70) * 4])
        if o[0] == "f": d = random.choice(F)
        a = random.choice([reg(),"sp"])
        lisp.append("(%s %s %d %s)" % (o,d,n,a));gnu.append("%s %s,%d(%s)" % (o,d,n,a))
    elif k == 5:
        n = random.choice([imm(),imm(20),random.randint(-2**31,2**31 - 1),random.randint(-40,40) << 12])
        d = random.choice(R[1:])
        lisp.append("(li %s %d)" % (d,n));gnu.append("li %s,%d" % (d,n))
    elif k == 6:
        o = random.choice("fadd.s fsub.s fmul.s fdiv.s fsqrt.s feq.s flt.s fle.s fcvt.w.s fcvt.s.w fmv.x.w fmv.w.x".split())
        f = [random.choice(F) for _ in range(3)]
        if o in ("feq.s","flt.s","fle.s","fcvt.w.s","fmv.x.w"): f[0] = d
        if o in ("fcvt.s.w","fmv.w.x"): f[1] = a
        if o in ("fsqrt.s","fcvt.w.s","fcvt.s.w","fmv.x.w","fmv.w.x"): f = f[:2]
        lisp.append("(%s %s)" % (o," ".join(f)));gnu.append(o + " " + ",".join(f) + (",rtz" if o == "fcvt.w.s" else ""))
    elif k == 7:
        near = random.choice([5,40,300,1200,COUNT]);t = "l%d" % min(COUNT - 1,max(0,i + random.randint(-near,near)))
        o = random.choice("beq bne blt bge bltu bgeu beq bne".split());b = random.choice([b,"zero"])
        lisp.append("(%s %s %s %s)" % (o,a,b,t));gnu.append("%s %s,%s,%s" % (o,a,b,t))
    else:
        t = "l%d" % min(COUNT - 1,max(0,i + random.randint(-1500,1500)))
        o = random.choice(["j","jal","jalr"])
        if o == "j": lisp.append("(j %s)" % t);gnu.append("j " + t)
        elif o == "jal": lisp.append("(jal ra %s)" % t);gnu.append("jal ra," + t)
        else: d = random.choice(["ra","zero"]);n = random.choice([0,0,imm()]);lisp.append("(jalr %s %d %s)" % (d,n,a));gnu.append("jalr %s,%d(%s)" % (d,n,a))

with tempfile.TemporaryDirectory() as d:
    p = lambda n:os.path.join(d,n)
    open(p("a.lisp"),"w").write("""(let ((code nil)) (dolist (x (assemble '(%s))) (push (logand (car x) 255) code) (push (logand (ash (car x) -8) 255) code)
      (when (= (cdr x) 4) (push (logand (ash (car x) -16) 255) code) (push (logand (ash (car x) -24) 255) code)))
      (%%write-bytes "%s" (nreverse code)))""" % ("\n".join(lisp),p("ours")))
    open(p("a.s"),"w").write(".option norelax\n" + "\n".join(gnu) + "\n")
    subprocess.run([sys.executable,"-B",source + "/bootstrap/lisp.py",source + "/lisp/base/macros.lisp",source + "/lisp/compiler/assembler.lisp",p("a.lisp")],check = True)
    subprocess.run([tool + "as","-march=rv32imafc","-mno-relax","-o",p("a.o"),p("a.s")],check = True)
    subprocess.run([tool + "objcopy","-O","binary","-j",".text",p("a.o"),p("gnu")],check = True)
    ours,theirs = open(p("ours"),"rb").read(),open(p("gnu"),"rb").read()
    if ours == theirs: print("%d instructions, %d bytes, all the same" % (COUNT,len(ours)));sys.exit(0)
    if not BRANCHES:
        print("ours is %d bytes, GNU's %d" % (len(ours),len(theirs)))
        at = next(i for i in range(0,min(len(ours),len(theirs)),2) if ours[i:i + 2] != theirs[i:i + 2])
        text = subprocess.run([tool + "objdump","-d",p("a.o")],capture_output = True,text = True).stdout
        print("The first difference is at %x : ours is %s" % (at,ours[at:at + 4][::-1].hex()))
        print("\n".join(l for l in text.split("\n") if re.match("^ *[0-9a-f]+:\t",l) and abs(int(l.split(":")[0],16) - at) < 6))
        sys.exit(1)

    def meaning(name):
        text = subprocess.run([tool + "objdump","-D","-b","binary","-m","riscv:rv32","-M","no-aliases,numeric",p(name)],capture_output = True,text = True,check = True).stdout
        found = [(int(m[1],16),len(m[2]) // 2,m[3].replace("c.",""),re.sub(r"\s*#.*| <.*","",m[4])) for m in re.finditer(r"^ *([0-9a-f]+):\t([0-9a-f]+) *\t(\S+)\t?(.*)$",text,re.M)]
        inverse = { "beq":"bne","bne":"beq","blt":"bge","bge":"blt","bltu":"bgeu","bgeu":"bltu","beqz":"bnez","bnez":"beqz" }
        aimed = { int(x[3].rpartition(",")[2],16) for x in found if x[2] in inverse or x[2] in ("j","jal") }
        r,i = [],0
        while i < len(found):
            at,size,op,rest = found[i]
            target = None
            if op in inverse or op in ("j","jal"):
                rest,_,target = rest.rpartition(",");target = int(target,16)
                if op in ("beqz","bnez"): op = op[:3];rest += ",x0"
                if op == "j": op = "jal";rest = "x0"
                if op == "jal" and rest == "": rest = "x1"
                if op in inverse and i + 1 < len(found):                            # Round a jump, as it was too far
                    n = found[i + 1]
                    if n[0] not in aimed and n[2] in ("j","jal") and target == n[0] + n[1] and (n[2] == "j" or n[3].startswith("x0,")):
                        op = inverse[op];target = int(n[3].rpartition(",")[2],16);i += 1
            else: op,rest = "",""                                                   # The other run has compared these
            r.append((at,op,rest,target));i += 1
        where = { x[0]:n for n,x in enumerate(r) }
        return [(op,rest,where.get(t,"nowhere") if t is not None else None) for _,op,rest,t in r]
    a,b = meaning("ours"),meaning("gnu")
    if a == b and all(x[2] != "nowhere" for x in a):
        print("%d instructions with branches, %d bytes, and GNU's %d, which do the same" % (COUNT,len(ours),len(theirs)));sys.exit(0)
    n = next((i for i in range(min(len(a),len(b))) if a[i] != b[i] or a[i][2] == "nowhere"),-1)
    print("%d and %d instructions. The first difference is number %d :" % (len(a),len(b),n),a[n],b[n]);sys.exit(1)

# *******************************************************************************************
#
#       Name :      lisp.py
#       Purpose :   A small Common Lisp in Python, enough to run the compiler the first time.
#       Date :      27th December 2026
#       Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
#
# *******************************************************************************************
#
#       python3 lisp.py <file.lisp> ...         loads them in order
#
#       Each form is turned into Python closures, which are then run. A closure takes the variables,
#       which are lists : element 0 is the list outside it.
#
#       Not here : packages (a : in a name is part of it), declarations (ignored), and special
#       variables that threads could see. defvar, defparameter and * round a name make one special.
#

import sys,os,struct

sys.setrecursionlimit(200000)

class Symbol:
    __slots__ = ("name","value","function","macro","plist","special")
    def __init__(self,name):
        self.name = name;self.value = None;self.function = None;self.macro = None;self.plist = {};self.special = False
    def __repr__(self): return self.name

class Cons:
    __slots__ = ("car","cdr")
    def __init__(self,car,cdr): self.car = car;self.cdr = cdr

class Char:
    __slots__ = ("code",)
    def __init__(self,code): self.code = code

class LispError(Exception): pass

class Leave(Exception):                                                             # return-from, go and throw
    def __init__(self,tag,value): self.tag = tag;self.value = value

class Table(dict): isEqual = False                                                  # A hash table

class Values(tuple): pass                                                           # Any number of values but one

symbols = {}
characters = [Char(i) for i in range(256)]

def S(name):
    s = symbols.get(name)
    if s is None:
        s = symbols[name] = Symbol(name)
        if name[0] == ":": s.value = s;s.special = True
    return s

NIL = S("NIL");T = S("T");NIL.value = NIL;T.value = T;NIL.special = T.special = True
QUOTE,FUNCTION,LAMBDA,DECLARE = S("QUOTE"),S("FUNCTION"),S("LAMBDA"),S("DECLARE")
QUASI,UNQUOTE,SPLICE = S("QUASIQUOTE"),S("UNQUOTE"),S("UNQUOTE-SPLICING")
OPTIONAL,REST,BODY,KEY = S("&OPTIONAL"),S("&REST"),S("&BODY"),S("&KEY")

def makeList(items,tail = NIL):
    for i in reversed(items): tail = Cons(i,tail)
    return tail

def items(l):
    r = []
    while type(l) is Cons: r.append(l.car);l = l.cdr
    if l is not NIL: raise LispError("a list ends in %s" % show(l))
    return r

def one(v): return (v[0] if v else NIL) if type(v) is Values else v

# *******************************************************************************************
#                                           Reading
# *******************************************************************************************

names = { "SPACE":32,"NEWLINE":10,"TAB":9,"RETURN":13,"BACKSPACE":8,"RUBOUT":127,"ESCAPE":27,"NULL":0,"PAGE":12 }
END = object()

class Reader:
    def __init__(self,text): self.text = text;self.at = 0

    def skip(self):
        t = self.text
        while self.at < len(t):
            c = t[self.at]
            if c.isspace(): self.at += 1
            elif c == ";":
                n = t.find("\n",self.at);self.at = len(t) if n < 0 else n
            elif t.startswith("#|",self.at):
                depth = 0
                while True:
                    if t.startswith("#|",self.at): depth += 1;self.at += 2
                    elif t.startswith("|#",self.at): depth -= 1;self.at += 2
                    else: self.at += 1
                    if depth == 0: break
                    if self.at >= len(t): raise LispError("#| has no end")
            else: return True
        return False

    def token(self):
        start = self.at
        while self.at < len(self.text) and not self.text[self.at].isspace() and self.text[self.at] not in "()'\"`,;": self.at += 1
        return self.text[start:self.at]

    def read(self):
        if not self.skip(): return END
        t = self.text;c = t[self.at];self.at += 1
        if c == "(": return self.list()
        if c == ")": raise LispError("one ) too many, at line %d" % (t.count("\n",0,self.at) + 1))
        if c == "'": return makeList([QUOTE,self.read()])
        if c == "`": return makeList([QUASI,self.read()])
        if c == ",":
            if t[self.at] == "@": self.at += 1;return makeList([SPLICE,self.read()])
            return makeList([UNQUOTE,self.read()])
        if c == '"':
            r = []
            while t[self.at] != '"':
                if t[self.at] == "\\": self.at += 1
                r.append(t[self.at]);self.at += 1
            self.at += 1
            return "".join(r)
        if c == "#":
            d = t[self.at];self.at += 1
            if d == "'": return makeList([FUNCTION,self.read()])
            if d == "(": return items(self.list())
            if d == "\\":
                start = self.at;self.at += 1;self.token()
                n = t[start:self.at]
                return characters[ord(n) if len(n) == 1 else names[n.upper()]]
            if d in "xXbBoO": return int(self.token(),{ "x":16,"b":2,"o":8 }[d.lower()])
            raise LispError("#%s isn't known" % d)
        self.at -= 1
        n = self.token()
        try: return int(n)
        except ValueError: pass
        if n[0] in "+-.0123456789":
            try: return float(n)
            except ValueError: pass
        return S(n.upper())

    def list(self):
        line = self.text.count("\n",0,self.at) + 1
        r = []
        while True:
            if not self.skip(): raise LispError("the ( at line %d has no )" % line)
            if self.text[self.at] == ")": self.at += 1;return makeList(r)
            if self.text[self.at] == "." and self.text[self.at + 1].isspace():
                self.at += 1
                tail = self.read();self.skip();self.at += 1
                return makeList(r,tail)
            r.append(self.read())

# *******************************************************************************************
#                                           Printing
# *******************************************************************************************

def show(x,escape = True):
    if type(x) is Symbol: return x.name
    if type(x) is Cons:
        if x.car is QUOTE and type(x.cdr) is Cons and x.cdr.cdr is NIL: return "'" + show(x.cdr.car,escape)
        r = []
        while type(x) is Cons: r.append(show(x.car,escape));x = x.cdr
        return "(" + " ".join(r) + (")" if x is NIL else " . " + show(x,escape) + ")")
    if type(x) is str: return '"' + x.replace("\\","\\\\").replace('"','\\"') + '"' if escape else x
    if type(x) is Char:
        if not escape: return chr(x.code)
        return "#\\" + next((n.capitalize() for n,c in names.items() if c == x.code),chr(x.code))
    if type(x) is list: return "#(" + " ".join(show(i,escape) for i in x) + ")"
    if type(x) is Values: return " ".join(show(i,escape) for i in x)
    return repr(x) if type(x) in (int,float) else "#<%s>" % type(x).__name__

# *******************************************************************************************
#                                       Forms to closures
# *******************************************************************************************

class Scope:                                                                        # What the names mean, while making closures
    def __init__(self,names,outer): self.names = list(names);self.outer = outer

class Tag:                                                                          # A name for a block, or a local function
    def __init__(self,kind,symbol): self.kind = kind;self.symbol = symbol

def find(scope,symbol,kind = None):
    depth = 0
    while scope is not None:
        for i in range(len(scope.names) - 1,-1,-1):
            n = scope.names[i]
            if (n is symbol) if kind is None else (type(n) is Tag and n.kind == kind and n.symbol is symbol): return depth,i + 1,n
        scope = scope.outer;depth += 1
    return None

def reach(place):
    depth,i,_ = place
    if depth == 0: return lambda e:e[i]
    if depth == 1: return lambda e:e[0][i]
    if depth == 2: return lambda e:e[0][0][i]
    def f(e):
        for _ in range(depth): e = e[0]
        return e[i]
    return f

special = {}
def form(name):
    def f(function): special[S(name)] = function;return function
    return f

def expandOnce(x,scope):
    if type(x) is Cons and type(x.car) is Symbol and x.car.macro is not None and find(scope,x.car,"function") is None:
        return one(x.car.macro(*items(x.cdr))),True
    return x,False

def make(x,scope):
    if type(x) is Symbol:
        if not x.special:
            place = find(scope,x)
            if place is not None: return reach(place)
        def f(e):
            if x.value is None: raise LispError("%s has no value" % x.name)
            return x.value
        return f
    if type(x) is not Cons: return lambda e:x
    head = x.car
    if type(head) is Symbol:
        place = find(scope,head,"function")
        if place is not None: return call(reach(place),x.cdr,scope)
        if head in special: return special[head](x.cdr,scope)
        if head.macro is not None: return make(expandOnce(x,scope)[0],scope)
        arguments = [make(a,scope) for a in items(x.cdr)]
        n = len(arguments)
        def undefined(): raise LispError("%s has no function" % head.name)
        if n == 1:
            a = arguments[0]
            return lambda e:(head.function or undefined())(one(a(e)))
        if n == 2:
            a,b = arguments
            return lambda e:(head.function or undefined())(one(a(e)),one(b(e)))
        return lambda e:(head.function or undefined())(*[one(a(e)) for a in arguments])
    return call(make(head,scope),x.cdr,scope)

def call(function,arguments,scope):
    arguments = [make(a,scope) for a in items(arguments)]
    return lambda e:function(e)(*[one(a(e)) for a in arguments])

def body(forms,scope):
    f = [make(x,scope) for x in items(forms) if not (type(x) is Cons and x.car is DECLARE)]
    if len(f) == 0: return lambda e:NIL
    if len(f) == 1: return f[0]
    first,last = f[:-1],f[-1]
    def run(e):
        for i in first: i(e)
        return last(e)
    return run

def bindSpecials(specials,run):                                                     # Give special variables their new values while it runs
    if not specials: return run
    def f(e):
        old = [s.value for s,_ in specials]
        for s,i in specials: s.value = e[i]
        try: return run(e)
        finally:
            for (s,_),v in zip(specials,old): s.value = v
    return f

def function(parameters,forms,scope,name = None):
    required,optional,keys,rest,state = [],[],[],None,None
    while parameters is not NIL:
        if type(parameters) is Symbol: rest = parameters;break                      # (a b . c), which macros may have
        p = parameters.car;parameters = parameters.cdr
        if p in (OPTIONAL,REST,BODY,KEY) and type(p) is Symbol: state = p
        elif state is None: required.append(p)
        elif state in (REST,BODY): rest = p
        else: (optional if state is OPTIONAL else keys).append(items(p) if type(p) is Cons else [p])
    names,destructure = [],[]
    for p in required:
        if type(p) is Cons: destructure.append((len(names) + 1,p));names.append(None)
        else: names.append(p)
    inner = Scope(names,scope)
    def add(symbol): inner.names.append(symbol);return len(inner.names)
    def default(o):
        value = make(o[1],inner) if len(o) > 1 else (lambda e:NIL)
        add(o[0])
        given = len(o) > 2
        if given: add(o[2])
        return value,given
    optional = [default(o) for o in optional]
    if rest is not None:
        if type(rest) is Cons: destructure.append((add(None),rest))
        else: add(rest)
    keys = [(S(":" + k[0].name),) + default(k) for k in keys]
    for i,pattern in reversed(destructure):                                         # Patterns inside patterns are done by a function in a function
        forms = makeList([Cons(S("%DESTRUCTURE"),Cons(i,Cons(pattern,forms)))])
    specials = [(s,i + 1) for i,s in enumerate(inner.names) if type(s) is Symbol and s.special]
    run = bindSpecials(specials,body(forms,inner))
    n = len(required);most = n + len(optional)
    label = name or "a function"
    if not optional and rest is None and not keys:
        def maker(e):
            def f(*a):
                if len(a) != n: raise LispError("%s was given %d arguments, not %d" % (label,len(a),n))
                return run([e,*a])
            return f
        return maker
    def maker(e):
        def f(*a):
            count = len(a)
            if count < n or (count > most and rest is None and not keys): raise LispError("%s was given %d arguments" % (label,count))
            v = [e,*a[:n]]
            i = n
            for value,given in optional:
                v.append(a[i] if i < count else one(value(v)))
                if given: v.append(T if i < count else NIL)
                i += 1
            if rest is not None: v.append(makeList(a[most:]))
            if keys:
                got = {}
                for j in range(most,count,2): got.setdefault(a[j],a[j + 1])
                for k,value,given in keys:
                    v.append(got[k] if k in got else one(value(v)))
                    if given: v.append(T if k in got else NIL)
            return run(v)
        return f
    return maker

@form("%DESTRUCTURE")
def _(x,scope):
    i,pattern = x.car,x.cdr.car
    f = function(pattern,x.cdr.cdr,scope,"a pattern")
    return lambda e:f(e)(*items(e[i]))

@form("QUOTE")
def _(x,scope): v = x.car;return lambda e:v

@form("PROGN")
def _(x,scope): return body(x,scope)

@form("DECLARE")
def _(x,scope): return lambda e:NIL

@form("IF")
def _(x,scope):
    test,yes = make(x.car,scope),make(x.cdr.car,scope)
    no = make(x.cdr.cdr.car,scope) if x.cdr.cdr is not NIL else (lambda e:NIL)
    return lambda e:yes(e) if one(test(e)) is not NIL else no(e)

@form("SETQ")
def _(x,scope):
    x = items(x);steps = []
    for symbol,value in zip(x[::2],x[1::2]):
        value = make(value,scope);place = None if symbol.special else find(scope,symbol)
        if place is None:
            def f(e,symbol = symbol,value = value): symbol.value = v = one(value(e));return v
        elif place[0] == 0:
            def f(e,i = place[1],value = value): e[i] = v = one(value(e));return v
        else:
            def f(e,depth = place[0],i = place[1],value = value):
                v = one(value(e))
                for _ in range(depth): e = e[0]
                e[i] = v
                return v
        steps.append(f)
    if len(steps) == 1: return steps[0]
    def run(e):
        v = NIL
        for s in steps: v = s(e)
        return v
    return run

def variable(b): return (b.car,b.cdr.car if b.cdr is not NIL else NIL) if type(b) is Cons else (b,NIL)

@form("LET")
def _(x,scope):
    b = [variable(i) for i in items(x.car)]
    values = [make(v,scope) for _,v in b];inner = Scope([s for s,_ in b],scope)
    run = bindSpecials([(s,i + 1) for i,(s,_) in enumerate(b) if s.special],body(x.cdr,inner))
    if len(values) == 1:
        value = values[0]
        return lambda e:run([e,one(value(e))])
    return lambda e:run([e,*[one(v(e)) for v in values]])

@form("LET*")
def _(x,scope):
    b = items(x.car)
    if len(b) <= 1: return special[S("LET")](x,scope)
    return special[S("LET")](Cons(makeList(b[:1]),makeList([Cons(S("LET*"),Cons(makeList(b[1:]),x.cdr))])),scope)

def locals(x,scope,isRecursive):
    f = [items(i)[:2] + [i.cdr.cdr] for i in items(x.car)]
    inner = Scope([Tag("function",i[0]) for i in f],scope)
    makers = [function(p,makeList([Cons(S("BLOCK"),Cons(n,b))]),inner if isRecursive else scope,n.name) for n,p,b in f]
    run = body(x.cdr,inner)
    def go(e):
        v = [e]
        for m in makers: v.append(m(v if isRecursive else e))
        return run(v)
    return go

@form("FLET")
def _(x,scope): return locals(x,scope,False)

@form("LABELS")
def _(x,scope): return locals(x,scope,True)

@form("FUNCTION")
def _(x,scope):
    f = x.car
    if type(f) is Cons: return function(f.cdr.car,f.cdr.cdr,scope)
    place = find(scope,f,"function")
    if place is not None: return reach(place)
    def get(e):
        if f.function is None: raise LispError("%s has no function" % f.name)
        return f.function
    return get

@form("LAMBDA")
def _(x,scope): return function(x.car,x.cdr,scope)

@form("BLOCK")
def _(x,scope):
    run = body(x.cdr,Scope([Tag("block",x.car)],scope))
    def f(e):
        tag = object()
        try: return run([e,tag])
        except Leave as l:
            if l.tag is not tag: raise
            return l.value
    return f

@form("RETURN-FROM")
def _(x,scope):
    place = find(scope,x.car,"block")
    if place is None: raise LispError("there is no block called %s" % x.car.name)
    get = reach(place);value = make(x.cdr.car,scope) if x.cdr is not NIL else (lambda e:NIL)
    def f(e): raise Leave(get(e),value(e))
    return f

@form("TAGBODY")
def _(x,scope):
    forms,where = [],{}
    for i in items(x):
        if type(i) is Cons: forms.append(i)
        else: where[i] = len(forms)
    inner = Scope([Tag("go",t) for t in where],scope)
    run = [make(i,inner) for i in forms];targets = list(where.values());n = len(run)
    def f(e):
        tags = [object() for _ in targets];v = [e,*tags];i = 0
        while i < n:
            try:
                while i < n: run[i](v);i += 1
            except Leave as l:
                if l.tag not in tags: raise
                i = targets[tags.index(l.tag)]
        return NIL
    return f

@form("GO")
def _(x,scope):
    place = find(scope,x.car,"go")
    if place is None: raise LispError("there is no tag called %s" % show(x.car))
    get = reach(place)
    def f(e): raise Leave(get(e),NIL)
    return f

@form("%WHILE")                                                                     # Quicker than tagbody. The compiler has it too
def _(x,scope):
    test,run = make(x.car,scope),body(x.cdr,scope)
    def f(e):
        while one(test(e)) is not NIL: run(e)
        return NIL
    return f

@form("CATCH")
def _(x,scope):
    tag,run = make(x.car,scope),body(x.cdr,scope)
    def f(e):
        t = one(tag(e))
        try: return run(e)
        except Leave as l:
            if l.tag is not t: raise
            return l.value
    return f

@form("UNWIND-PROTECT")
def _(x,scope):
    run,after = make(x.car,scope),body(x.cdr,scope)
    def f(e):
        try: return run(e)
        finally: after(e)
    return f

@form("MULTIPLE-VALUE-CALL")
def _(x,scope):
    f,values = make(x.car,scope),[make(i,scope) for i in items(x.cdr)]
    def run(e):
        a = []
        for v in values:
            v = v(e)
            if type(v) is Values: a.extend(v)
            else: a.append(v)
        return one(f(e))(*a)
    return run

@form("MULTIPLE-VALUE-PROG1")
def _(x,scope):
    first,rest = make(x.car,scope),body(x.cdr,scope)
    def f(e): v = first(e);rest(e);return v
    return f

@form("QUASIQUOTE")
def _(x,scope): return make(quasi(x.car,1),scope)

def quasi(x,depth):
    if type(x) is not Cons: return x if type(x) not in (Symbol,) else makeList([QUOTE,x])
    if x.car is UNQUOTE:
        return x.cdr.car if depth == 1 else makeList([S("LIST"),makeList([QUOTE,UNQUOTE]),quasi(x.cdr.car,depth - 1)])
    if x.car is QUASI: return makeList([S("LIST"),makeList([QUOTE,QUASI]),quasi(x.cdr.car,depth + 1)])
    if type(x.car) is Cons and x.car.car is SPLICE and depth == 1:
        return x.car.cdr.car if x.cdr is NIL else makeList([S("APPEND"),x.car.cdr.car,quasi(x.cdr,depth)])
    return makeList([S("CONS"),quasi(x.car,depth),quasi(x.cdr,depth)])

@form("DEFUN")
def _(x,scope):
    n = x.car;f = function(x.cdr.car,makeList([Cons(S("BLOCK"),Cons(n,x.cdr.cdr))]),scope,n.name)
    def run(e): n.function = f(e);n.macro = None;return n
    return run

@form("DEFMACRO")
def _(x,scope):
    n = x.car;f = function(x.cdr.car,makeList([Cons(S("BLOCK"),Cons(n,x.cdr.cdr))]),scope,n.name)
    def run(e): n.macro = f(e);return n
    return run

def defineVariable(x,scope,isAlways):
    n = x.car;n.special = True
    value = make(x.cdr.car,scope) if x.cdr is not NIL else None
    def run(e):
        if value is not None and (isAlways or n.value is None): n.value = one(value(e))
        return n
    return run

@form("DEFVAR")
def _(x,scope): return defineVariable(x,scope,False)
@form("DEFPARAMETER")
def _(x,scope): return defineVariable(x,scope,True)
@form("DEFCONSTANT")
def _(x,scope): return defineVariable(x,scope,True)

# *******************************************************************************************
#                                           Functions
# *******************************************************************************************

def define(name):
    def f(function): S(name).function = function;return function
    return f

def B(v): return T if v else NIL
def isEql(a,b): return a is b or (type(a) is type(b) and type(a) in (int,float) and a == b)
def isEqual(a,b):
    while type(a) is Cons and type(b) is Cons:
        if not isEqual(a.car,b.car): return False
        a = a.cdr;b = b.cdr
    return isEql(a,b) or (type(a) is str and type(b) is str and a == b)

def number(*a):
    for i in a:
        if type(i) not in (int,float): raise LispError("%s isn't a number" % show(i))

def compare(name,test):
    def f(*a): number(*a);return B(all(test(x,y) for x,y in zip(a,a[1:])))
    S(name).function = f
for n,t in { "=":lambda x,y:x == y,"<":lambda x,y:x < y,">":lambda x,y:x > y,"<=":lambda x,y:x <= y,">=":lambda x,y:x >= y }.items(): compare(n,t)

def fold(name,start,step):
    def f(*a):
        number(*a);v = start
        for i in a: v = step(v,i)
        return v
    S(name).function = f
fold("+",0,lambda x,y:x + y);fold("*",1,lambda x,y:x * y)
fold("LOGAND",-1,lambda x,y:x & y);fold("LOGIOR",0,lambda x,y:x | y);fold("LOGXOR",0,lambda x,y:x ^ y)

@define("-")
def _(a,*b):
    number(a,*b)
    if not b: return -a
    for i in b: a -= i
    return a

def tdiv(a,b):
    if b == 0: raise LispError("division by 0")
    q = abs(a) // abs(b)
    return q if (a < 0) == (b < 0) else -q
S("FLOOR").function = lambda a,b = 1:Values((a // b,a % b))
S("TRUNCATE").function = lambda a,b = 1:Values((tdiv(a,b),a - b * tdiv(a,b)))
S("MOD").function = lambda a,b:a % b
S("REM").function = lambda a,b:a - b * tdiv(a,b)
S("ASH").function = lambda a,n:a << n if n >= 0 else a >> -n
S("LOGNOT").function = lambda a:~a
S("INTEGER-LENGTH").function = lambda a:(a if a >= 0 else ~a).bit_length()
S("%FLOAT-BITS").function = lambda a:struct.unpack("<I",struct.pack("<f",a))[0]

def car(x):
    if type(x) is Cons: return x.car
    if x is NIL: return NIL
    raise LispError("car of %s" % show(x))
def cdr(x):
    if type(x) is Cons: return x.cdr
    if x is NIL: return NIL
    raise LispError("cdr of %s" % show(x))
S("CONS").function = Cons;S("CAR").function = car;S("CDR").function = cdr
@define("RPLACA")
def _(c,v): c.car = v;return c
@define("RPLACD")
def _(c,v): c.cdr = v;return c
S("LIST").function = lambda *a:makeList(a)

for n,t in { "CONSP":Cons,"SYMBOLP":Symbol,"STRINGP":str,"CHARACTERP":Char,"INTEGERP":int,"FLOATP":float,"HASH-TABLE-P":Table,"VECTORP":list }.items():
    S(n).function = lambda x,t = t:B(type(x) is t)
S("FUNCTIONP").function = lambda x:B(callable(x))
S("EQ").function = S("EQL").function = lambda a,b:B(isEql(a,b))
S("EQUAL").function = lambda a,b:B(isEqual(a,b))
S("VALUES").function = lambda *a:a[0] if len(a) == 1 else Values(a)
S("FUNCALL").function = lambda f,*a:(f.function if type(f) is Symbol else f)(*a)
S("APPLY").function = lambda f,*a:(f.function if type(f) is Symbol else f)(*a[:-1],*items(a[-1]))

S("SYMBOL-NAME").function = lambda s:s.name.lstrip(":")
S("INTERN").function = S
S("KEYWORDP").function = lambda s:B(type(s) is Symbol and s.name[0] == ":")
S("GET").function = lambda s,k,d = NIL:s.plist.get(k,d)
@define("%PUT")
def _(s,k,v): s.plist[k] = v;return v
counter = [0]
@define("GENSYM")
def _(prefix = "G"): counter[0] += 1;return Symbol("%s%d" % (prefix,counter[0]))
S("MACRO-FUNCTION").function = lambda s:s.macro or NIL
S("SPECIAL-VARIABLE-P").function = lambda s:B(s.special)
@define("%PROCLAIM-SPECIAL")
def _(s): s.special = True;return s
S("BOUNDP").function = lambda s:B(s.value is not None)
S("SYMBOL-VALUE").function = lambda s:s.value
S("MACROEXPAND-1").function = lambda x:Values((lambda r:(r[0],B(r[1])))(expandOnce(x,None)))
S("EVAL").function = lambda x:make(x,None)(None)

S("CHAR-CODE").function = lambda c:c.code
S("CODE-CHAR").function = lambda n:characters[n]
S("STRING-UPCASE").function = lambda s:(s.name if type(s) is Symbol else s).upper()
S("STRING=").function = lambda a,b:B(a == b)
S("STRING<").function = lambda a,b:B(a < b)
S("%CONCATENATE").function = lambda *a:"".join(show(i,False) for i in a)
S("%SHOW").function = lambda x:show(x)

def equalKey(k): return ("(",equalKey(k.car),equalKey(k.cdr)) if type(k) is Cons else (type(k),k) if type(k) is str else eqlKey(k)
def eqlKey(k): return (type(k),k) if type(k) in (int,float) else (id(k),)
def key(k,h): return equalKey(k) if h.isEqual else eqlKey(k)
@define("MAKE-HASH-TABLE")
def _(*a):
    h = Table();h.isEqual = len(a) == 2 and getattr(a[1],"name","") == "EQUAL"
    return h
@define("GETHASH")
def _(k,h,d = NIL): v = h.get(key(k,h));return Values((d,NIL)) if v is None else Values((v[1],T))
@define("%PUTHASH")
def _(k,h,v): h[key(k,h)] = (k,v);return v
@define("REMHASH")
def _(k,h): return B(h.pop(key(k,h),None) is not None)
@define("MAPHASH")
def _(f,h):
    for k,v in list(h.values()): f(k,v)
    return NIL
S("HASH-TABLE-COUNT").function = len

S("MAKE-ARRAY").function = lambda n,*k:[k[i + 1] for i in range(0,len(k),2) if k[i].name == ":INITIAL-ELEMENT"][:1] * n or [NIL] * n
S("VECTOR").function = lambda *a:list(a)
@define("LENGTH")
def _(x): return len(items(x)) if type(x) in (Cons,Symbol) else len(x)
@define("AREF")
def _(a,i):
    if i < 0 or i >= len(a): raise LispError("element %d of %d" % (i,len(a)))
    return characters[ord(a[i])] if type(a) is str else a[i]
S("CHAR").function = S("SVREF").function = S("AREF").function
@define("%ASET")
def _(a,i,v): a[i] = v;return v
S("MAKE-BYTES").function = lambda n:bytearray(n)

@define("ERROR")
def _(text,*a): raise LispError(" ".join([show(text,False)] + [show(i) for i in a]))
@define("THROW")
def _(tag,v): raise Leave(tag,v)
@define("PRINT")
def _(x): print(show(x));return x
@define("PRINC")
def _(x): sys.stdout.write(show(x,False));return x
@define("TERPRI")
def _(): print();return NIL

def loadText(text,name):
    r = Reader(text)
    while True:
        x = r.read()
        if x is END: return T
        try: make(x,None)(None)
        except LispError as e: raise LispError("%s, in %s of %s" % (e,show(x)[:60],name)) from None
        except (AttributeError,TypeError,IndexError,ValueError) as e: raise LispError("%s, in %s of %s" % (e,show(x)[:60],name)) from None

@define("LOAD")
def load(name):
    with open(name,encoding = "latin-1") as f: return loadText(f.read(),name)

@define("%READ-FILE")                                                               # All the forms in a file
def _(name):
    with open(name,encoding = "latin-1") as f: r = Reader(f.read())
    forms = []
    while True:
        x = r.read()
        if x is END: return makeList(forms)
        forms.append(x)

@define("%WRITE-BYTES")
def _(name,b):
    with open(name,"wb") as f: f.write(bytes(b if type(b) is bytearray else items(b)))
    return T

if __name__ == "__main__":
    import threading
    threading.stack_size(512 * 1024 * 1024)                                         # Lisp recurses more than Python expects
    status = [1]
    def main():
        try:
            for n in sys.argv[1:]: load(n)
            status[0] = 0
        except LispError as e: print("Error :",e)
    t = threading.Thread(target = main);t.start();t.join()
    sys.exit(status[0])

#!/usr/bin/env python3
# *******************************************************************************************
#
#       Name :      languagedoc.py
#       Purpose :   Make documents/language.md, the list of everything in the language, from its source.
#       Date :      27th December 2026
#       Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
#
# *******************************************************************************************
#
#       languagedoc.py          Make it
#       languagedoc.py check    Only see that every definition in the Lisp has a comment above it, and that
#                               the list is up to date
#       languagedoc.py lisp     Print the same as Lisp, for documentation and describe in the machine
#
import glob,os,re,sys
top = os.path.join(os.path.dirname(os.path.abspath(__file__)),"..","..")
KINDS = { "defun":"Functions","defmacro":"Macros","defvar":"Variables","defstruct":"Structures, and conditions","defmethod":"Functions",
          "%define-comparison":"Functions","%define-search":"Functions" }
PARAMETERS = { "%define-comparison":"a &rest l","%define-search":"item s &key (test #'eql) (key #'identity) (start 0)" }
DEFINITION = re.compile(r"\((def[a-z-]*|%define-[a-z]+) \(?([^ ()]+) ?(.*)")

def Definitions(name):                                                          # Each as (kind, name, the rest of its line, comment)
    comment = []
    for line in open(name):
        m = DEFINITION.match(line)
        if m:
            yield m.group(1),m.group(2),m.group(3),comment
        comment = comment + [ line[3:].strip() ] if line.startswith(";;;") else []

def Description(comment):                                                       # What it does, and what it returns
    text,returns,isReturns = [],[],False
    for line in comment[:comment.index("")] if "" in comment else comment:
        text.append(line)
    for line in comment[comment.index(""):] if "" in comment else []:
        m = re.match(r"Returns  +(.*)",line)
        isReturns = isReturns or m is not None
        if isReturns:
            returns.append(m.group(1) if m else line)
    return " ".join(text).replace("*","\\*") + (" **Returns** " + " ".join(returns).replace("*","\\*") + "." if returns else "")

def Parameters(rest):                                                           # The list that rest starts with
    depth = 0
    for i,c in enumerate(rest):
        depth += (c == "(") - (c == ")")
        if depth == 0:
            return rest[1:i]
    return rest[1:]

def Quoted(text):                                                               # As a string in Lisp
    return '"' + text.replace("\\*","*").replace("**Returns**","Returns").replace("`","").replace("\\","\\\\").replace('"','\\"') + '"'

missing = 0
for name in sorted(glob.glob(os.path.join(top,"source/lisp/[bcr]*/*.lisp"))):
    for kind,what,rest,comment in Definitions(name):
        if not comment and kind != "defsetf":
            if sys.argv[1:] != [ "lisp" ]: print("No comment : {0} {1} in {2}".format(kind,what,os.path.relpath(name,top)))
            missing += 1

found = { kind:{} for kind in KINDS.values() }
files = [ "base/macros.lisp" ] + [ "runtime/" + f + ".lisp" for f in ("numbers","data","text","structures","evaluate","library","packages","objects","threads","streams","describe","listener","graphics","windows","textwindows","listwindows","editor","internet","music","uext","settings","system") ]
for name in files:
    for kind,what,rest,comment in Definitions(os.path.join(top,"source/lisp",name)):
        if kind in KINDS and not what.startswith("%") and what not in ("main","listen-to-user","name"):
            parameters = PARAMETERS.get(kind,Parameters(rest) if kind in ("defun","defmacro","defmethod") else "")
            found[KINDS[kind]][what] = ((what + " " + parameters).strip(),Description(comment))
if sys.argv[1:] == [ "lisp" ]:
    print("(dolist (x '(")
    for kind in found:
        for what,(call,text) in sorted(found[kind].items()):
            print("({0} {1} . {2})".format(what,Quoted(call),Quoted(text)))
    print(")) (%put (car x) '%documentation (cdr x)))")
    sys.exit(0)
out = [ "# Everything in the language","",
        "Made from the comments in the source by `source/scripts/languagedoc.py`, so don't change it by hand. [What is different from Common Lisp](compatibility.md) has the special forms, and the differences.","" ]
for kind in dict.fromkeys(KINDS.values()):
    out += [ "## " + kind,"","| | |","| --- | --- |" ]
    out += [ "| `{0}` | {1} |".format(*[ t.replace("|","\\|") for t in found[kind][n] ]) for n in sorted(found[kind]) ] + [ "" ]
text = "\n".join(out).rstrip() + "\n"
document = os.path.join(top,"documents/language.md")
if sys.argv[1:] == [ "check" ]:
    isOld = open(document).read() != text
    print("Every definition has a comment" if missing == 0 else "{0} have no comment".format(missing))
    print("documents/language.md is out of date : run languagedoc.py" if isOld else "documents/language.md is up to date")
    sys.exit(1 if missing or isOld else 0)
open(document,"w").write(text)
print("documents/language.md : {0} names".format(sum(len(v) for v in found.values())))

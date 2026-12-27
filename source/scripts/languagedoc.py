#!/usr/bin/env python3
# *******************************************************************************************
#
#       Name :      languagedoc.py
#       Purpose :   Make documents/language.md, the list of everything in the language, from its source.
#       Date :      27th December 2026
#       Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
#
# *******************************************************************************************
import os,re
top = os.path.join(os.path.dirname(os.path.abspath(__file__)),"..","..")
KINDS = { "defun":"Functions","defmacro":"Macros","defvar":"Variables","defstruct":"Structures, and conditions" }
found = { kind:{} for kind in KINDS.values() }
files = [ "base/macros.lisp" ] + [ "runtime/" + f + ".lisp" for f in ("numbers","data","text","structures","evaluate","library","packages","listener") ]
for name in files:
    for line in open(os.path.join(top,"source/lisp",name)):
        m = re.match(r"\((defun|defmacro|defvar|defstruct) \(?([^ ()]+) ?(.*)",line)
        if not m or m.group(2).startswith("%") or m.group(2) in ("main","listen-to-user"):
            continue
        rest,depth,parameters = m.group(3),0,""
        if m.group(1) in ("defun","defmacro"):
            for c in rest:
                parameters += c
                depth += (c == "(") - (c == ")")
                if depth == 0:
                    break
            parameters = parameters.strip()[1:-1]
        comment = re.search(r" ; (.*)",line)
        found[KINDS[m.group(1)]][m.group(2)] = (" ".join([m.group(2),parameters]).strip(),comment.group(1) if comment else "")
out = [ "# Everything in the language","",
        "Made from the source by `source/scripts/languagedoc.py`, so don't change it by hand. [What is different from Common Lisp](compatibility.md) has the special forms, and the differences. Where there is no note, it does what the Common Lisp function of that name does.","" ]
for kind in KINDS.values():
    out += [ "## " + kind,"","| | |","| --- | --- |" ]
    out += [ "| `{0}` | {1} |".format(*[ t.replace("|","\\|") for t in found[kind][n] ]) for n in sorted(found[kind]) ] + [ "" ]
open(os.path.join(top,"documents/language.md"),"w").write("\n".join(out).rstrip() + "\n")
print("documents/language.md : {0} names".format(sum(len(v) for v in found.values())))

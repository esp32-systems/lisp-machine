#!/usr/bin/env python3
# *******************************************************************************************
#
#       Name :      privatenames.py
#       Purpose :   List the compiler's own names, which nobody who types them should get.
#       Date :      27th December 2026
#       Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
#
# *******************************************************************************************
import glob,os,re
top = os.path.join(os.path.dirname(os.path.abspath(__file__)),"..","lisp")
def Names(pattern,kinds):
    text = "\n".join(open(f).read() for f in sorted(glob.glob(os.path.join(top,pattern))))
    return set(re.findall(r"^\((?:" + kinds + r") \(?([^ ()]+)",text,re.M))
ORDINARY = "defun|defmacro|defvar|defparameter|defconstant|defstruct"
public = Names("base/*.lisp",ORDINARY) | Names("runtime/*.lisp",ORDINARY) | Names("compiler/*.lisp",r"define-[a-z]+")
private = sorted(n for n in Names("compiler/*.lisp",ORDINARY) - public if not n.startswith("%"))
print("(defvar *private-names* '({0}))".format(" ".join(private)))

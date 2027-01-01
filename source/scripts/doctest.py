#!/usr/bin/env python3
# *******************************************************************************************
#
#       Name :      doctest.py
#       Purpose :   Run every example in the documents, and compare the answers.
#       Date :      27th December 2026
#       Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
#
# *******************************************************************************************
#
#       doctest.py <the kernel's test program> <world> <document> ...
#
#       An example is a block marked lisp. A line that starts with "> " is typed, as are those after it
#       that start with two spaces, and what follows is the answer. Each document has its own world,
#       which goes on from block to block, as its reader's does.
#
import os,re,subprocess,sys,tempfile

program,world,documents = sys.argv[1],sys.argv[2],sys.argv[3:]
wrong = total = 0
for name in documents:
    typed,expected,where,isLisp = [],[],[],False
    for number,line in enumerate(open(name).read().split("\n"),1):
        if line.startswith("```"):
            isLisp = line == "```lisp"
            isTyping = False
        elif isLisp and line.startswith("> "):
            typed.append(line[2:]);expected.append("");where.append(number)
            isTyping = True
        elif isLisp and isTyping and line.startswith("  "):
            typed[-1] += "\n" + line
        elif isLisp and typed:
            isTyping = False
            expected[-1] += line + "\n"
    if not typed:
        continue
    marks = [ '(cl:progn (cl:princ "@@{0}@@") cl:*)'.format(i) for i in range(len(typed) + 1) ]        # So that each answer can be found, and * stays
    text = "".join(m + "\n" + t + "\n" for m,t in zip(marks,typed)) + marks[-1] + "\n(%service 0 0 nil nil)\n"
    with tempfile.TemporaryDirectory() as storage:                                  # Its own SD card
        os.makedirs(os.path.join(storage,"software","lisp-machine"))
        output = subprocess.run([program,world],env = dict(os.environ,STORAGE = storage),input = text.encode(),stdout = subprocess.PIPE,timeout = 60).stdout.decode("latin-1")
    for i in range(len(typed)):
        start,end = "@@{0}@@".format(i),"@@{0}@@".format(i + 1)
        got = output.split(start)[1].split(end)[0] if start in output else "(nothing : it had stopped)"
        got = re.split(r"\n[^ \n]*> ",got,maxsplit = 1)[-1]                                              # After what princ returned
        got = got[2 * typed[i].count("\n"):] if got.startswith("  " * typed[i].count("\n")) else got
        got = re.sub(r"(^|\n)[^ \n]*> $",r"\1",got)
        total += 1
        if got.strip() != expected[i].strip():
            wrong += 1
            print("{0}:{1} : {2}\n   the document : {3!r}\n   the machine  : {4!r}".format(name,where[i],typed[i],expected[i].strip(),got.strip()))
print("{0} examples in the documents, {1} wrong".format(total,wrong))
sys.exit(1 if wrong else 0)

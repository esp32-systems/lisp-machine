#!/usr/bin/env python3
# *******************************************************************************************
# *******************************************************************************************
#
#       Name :      machine.py
#       Purpose :   What belongs to the Lisp machine in control.py.
#       Date :      28th December 2026
#       Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
#
# *******************************************************************************************
# *******************************************************************************************
#
#       control.py is the same in every system. The settings, and what they do, are at its start.
#
# *******************************************************************************************
# *******************************************************************************************

from control import *

NAME = "the Lisp machine"
GREETING = "LISPMCONTROL"
ROMS = ""
HAS = "sound network profile type"
PLAYERS = {}
TYPING = None                                                                   # It says how much is left
START_DIRECTORY = "/software/lisp-machine"

@Command("mouse <across> <down> [buttons]","move the mouse by this many dots, with buttons down (1 left, 2 right)","input",(2,3))
def MouseCommand(link,storage,words,args):
    link.Command("MOUSE",*[ "{0:X}".format(int(w) & 0xFFFF) for w in words ])

for word in "reset pause resume run status speed bench peek poke".split(): COMMANDS.pop(word,None) # There is no emulator to do these to

def Picture(link):                                                              # Rows of red, green and blue bytes
    rows = []
    for y in range(int(link.Command("DISPLAY").split()[1],16)):
        reply = link.Command("LINE","{0:X}".format(y))
        rows.append(rows[-1] if reply == "=" else b"".join(bytes.fromhex(reply[i+3:i+9]) * int(reply[i:i+3],16) for i in range(0,len(reply),9)))
    return rows

@Command("type <text>","type it ; \\n is RETURN, and @name is what is in a file","input",(1,MANY))
def TypeCommand(link,storage,words,args):
    if len(words) == 1 and words[0].startswith("@"):
        with open(words[0][1:]) as f: TypeText(link,f.read(),args.timeout)
    else: TypeText(link," ".join(words),args.timeout)

@Command("display","its size","picture")
def DisplayCommand(link,storage,words,args):
    print("{0} x {1}".format(*[ int(v,16) for v in link.Command("DISPLAY").split() ]))

@Command("load <local>","send a file of Lisp to /software/lisp-machine, and load it","files",(1,1))
def LoadCommand(link,storage,words,args):
    name = "/software/lisp-machine/" + os.path.basename(words[0])
    Put(storage,words[0],name)
    TypeText(link,'(load "{0}")\n'.format(name),args.timeout)

@Command("cores [seconds]","what each of the board's cores is doing (default : 10 seconds)",words = (0,1))
def CoresCommand(link,storage,words,args):
    seconds = float(words[0]) if words else 10
    link.Command("TASKS")
    time.sleep(seconds)
    reply,us = link.Command("TASKS"),seconds * 1e6
    if reply == "": print("(The PC has no tasks.)")
    for name,core,used in sorted(((n,int(c),int(u,16)) for n,c,u in (i.split(":") for i in reply.split(",") if i)),key = lambda t:(t[1],-t[2])):
        if used * 1000 > us: print("  {0:<12} : {1:<14} {2:5.1f}%".format("Core {0}".format(core) if core >= 0 else "Either core","idle" if name.startswith("IDLE") else name,used * 100 / us))

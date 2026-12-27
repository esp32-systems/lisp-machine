#!/usr/bin/env python3
# *******************************************************************************************
# *******************************************************************************************
#
#       Name :      control.py
#       Purpose :   Control the Lisp machine (on the board, or the PC) from the PC.
#       Date :      24th December 2026
#       Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
#
# *******************************************************************************************
# *******************************************************************************************
#
#       It talks to the control part (components/control) over the board's USB-C port, or the
#       runtime's TCP port (make run ARGS=-control). The board's log is off while it does.
#
#       Files on the storage (SD card) can be listed, copied, renamed and deleted, keys pressed,
#       the mouse moved, and the display saved.
#
#       Run with no arguments, or -h, for the commands. Needs pyserial for the board.
#
# *******************************************************************************************
# *******************************************************************************************

import argparse,os,socket,struct,subprocess,sys,time,zlib

DEFAULT_PORT = "COM3" if os.name == "nt" else "/dev/ttyACM0"
RUNTIME_PORT = "tcp:localhost:6565"
CHUNK = 4096                                                                    # Bytes a command carries

class ControlError(Exception):
    pass

# *******************************************************************************************
#
#                               The link to the board or runtime
#
# *******************************************************************************************

class Link:
    def __init__(self,port,verbose = False):
        self.verbose = verbose
        self.buffer = b""
        if port.startswith("tcp:"):
            host,number = port[4:].rsplit(":",1)
            try:
                self.socket = socket.create_connection((host,int(number)),timeout = 5)
            except OSError as e:
                raise ControlError("Can't connect to {0} : is the runtime running with -control ? ({1})".format(port,e))
            self.socket.setsockopt(socket.IPPROTO_TCP,socket.TCP_NODELAY,1)
            self.serial = None
        else:
            try:
                import serial
            except ImportError:
                raise ControlError("pyserial is needed for the board : pip install pyserial")
            try:
                self.serial = serial.Serial(port,115200,timeout = 0.1)
            except serial.SerialException as e:
                raise ControlError("Can't open {0} ({1})".format(port,e))
            self.socket = None
        self._Start()

    def _Send(self,data):
        if self.socket is not None:
            self.socket.sendall(data)
        else:
            self.serial.write(data)

    def _Receive(self):
        if self.socket is not None:
            self.socket.settimeout(0.1)
            try:
                data = self.socket.recv(65536)
                if data == b"":
                    raise ControlError("The connection was closed")
                return data
            except socket.timeout:
                return b""
        return self.serial.read(max(1,self.serial.in_waiting))

    def _ReadLine(self,timeout):
        end = time.time() + timeout
        while b"\n" not in self.buffer:
            if time.time() > end:
                raise ControlError("No reply")
            self.buffer += self._Receive()
        line,self.buffer = self.buffer.split(b"\n",1)
        return line.decode("latin-1").strip()

    #
    #       Start : HELLO, until it is answered, skipping any log text before it.
    #
    def _Start(self):
        for attempt in range(5):
            self._Send(b"\nHELLO\n")
            end = time.time() + 2
            while time.time() < end:
                try:
                    line = self._ReadLine(end - time.time())
                except ControlError:
                    break
                if line.startswith("OK LISPMCONTROL"):
                    time.sleep(0.05)                                            # Anything after it : discard.
                    self.buffer = b""
                    self._Receive()
                    self.lastReply = time.time()
                    return
        raise ControlError("The Lisp machine does not answer : is it running ?")

    #
    #       Send a command, return the reply after OK (or raise its error).
    #
    def Command(self,*words,timeout = 10):
        text = " ".join(str(w) for w in words)
        if time.time() - self.lastReply > 8:                                    # Gone quiet for 10s, the board ends the link.
            self.buffer = b""
            self._Start()
        if self.verbose:
            print(">",text[:100],file = sys.stderr)
        self._Send(text.encode("latin-1") + b"\n")
        reply = self._ReadLine(timeout)
        self.lastReply = time.time()
        if self.verbose:
            print("<",reply[:100],file = sys.stderr)
        if reply.startswith("ERR"):
            raise ControlError("{0} : {1}".format(words[0],reply[4:]))
        if not reply.startswith("OK"):
            raise ControlError("{0} : strange reply {1}".format(words[0],reply[:40]))
        return reply[3:]

    def Close(self):
        try:
            self.Command("BYE",timeout = 2)
        except Exception:
            pass
        if self.socket is not None:
            self.socket.close()
        else:
            self.serial.close()

def Hex(data):
    return data.hex().upper() if len(data) > 0 else ""

def Name(name):
    return Hex(name.encode("utf-8"))

# *******************************************************************************************
#
#                                   Files on the storage
#
# *******************************************************************************************

class Storage:
    def __init__(self,link):
        self.link = link

    def List(self,directory = "/"):
        reply = self.link.Command("DIR",Name(directory) or "2F")
        entries = []
        for item in reply.split(",") if reply != "" else []:
            kind,size,name = item.split(":",2)
            name = bytes.fromhex(name).decode("utf-8")
            if name not in (".",".."):
                entries.append((name,kind == "D",int(size,16)))
        return sorted(entries,key = lambda e: (not e[1],e[0].lower()))

    def Read(self,name,offset,count):
        return bytes.fromhex(self.link.Command("READ",Name(name),"{0:X}".format(offset),"{0:X}".format(count)))

    def ReadAll(self,name,progress = None):
        data = b""
        while True:
            part = self.Read(name,len(data),CHUNK)
            data += part
            if progress:
                progress(len(data))
            if len(part) < CHUNK:
                return data

    def Write(self,name,offset,data):
        self.link.Command("WRITE",Name(name),"{0:X}".format(offset),Hex(data))

    def WriteAll(self,name,data,progress = None):
        self.link.Command("CREATE",Name(name))
        for offset in range(0,len(data),CHUNK):
            self.Write(name,offset,data[offset:offset+CHUNK])
            if progress:
                progress(offset + len(data[offset:offset+CHUNK]))

    def WriteImage(self,name,local):
        """A big file that is mostly empty : its zeros aren't sent, and the empty end is only made."""
        size,runs = os.path.getsize(local),[]                                   # (is it zeros, offset, count)
        with open(local,"rb") as h:
            for offset in range(0,size,CHUNK):
                part = h.read(CHUNK)
                zero = part.count(0) == len(part)
                if zero and runs and runs[-1][0]: runs[-1][2] += len(part)
                else: runs.append([ zero,offset,len(part) ])
        total = sum(r[2] for r in runs if not r[0])
        self.link.Command("CREATE",Name(name))
        self.link.Command("WRITE",Name(name),"{0:X}".format(size - 1),"00",timeout = 300)
        progress,sent = Progress(name,total),0
        with open(local,"rb") as h:
            for n,(zero,offset,count) in enumerate(runs):
                if not zero:
                    h.seek(offset)
                    self.Write(name,offset,h.read(count))
                    sent += count
                    if progress: progress(sent)
                elif n < len(runs) - 1:
                    for at in range(offset,offset + count,65536):
                        self.link.Command("ZERO",Name(name),"{0:X}".format(at),"{0:X}".format(min(65536,offset + count - at)))
        print("{0} : {1} bytes, {2} sent".format(name,size,sent))

    def Delete(self,name):
        self.link.Command("DELETE",Name(name))

    def Rename(self,old,new):
        self.link.Command("RENAME",Name(old),Name(new))

    def MakeDirectory(self,name):
        self.link.Command("MKDIR",Name(name))

    def Exists(self,name):
        directory,_,leaf = name.rstrip("/").rpartition("/")
        return any(e[0] == leaf for e in self.List(directory or "/"))

# *******************************************************************************************
#
#                                       The machine
#
# *******************************************************************************************

#
#       Keys, by name, as their USB codes. SHIFT, CTRL, ALT and WIN are bits of a byte.
#
KEYS = { "return":0x28,"enter":0x28,"esc":0x29,"backspace":0x2A,"tab":0x2B,"space":0x2C,"-":0x2D,"=":0x2E,
         "[":0x2F,"]":0x30,"\\":0x31,";":0x33,"'":0x34,"`":0x35,",":0x36,".":0x37,"/":0x38,"caps":0x39,
         "print":0x46,"scroll":0x47,"pause":0x48,"insert":0x49,"home":0x4A,"pageup":0x4B,"delete":0x4C,
         "end":0x4D,"pagedown":0x4E,"right":0x4F,"left":0x50,"down":0x51,"up":0x52,"0":0x27 }
KEYS.update({ "kp{0}".format(i):0x59 + (i + 9) % 10 for i in range(10) })
KEYS.update({ "win":0xE3 })
KEYS.update({ chr(97 + i):4 + i for i in range(26) })
KEYS.update({ chr(49 + i):0x1E + i for i in range(9) })
KEYS.update({ "f{0}".format(i + 1):0x3A + i for i in range(12) })
MODIFIERS = { "ctrl":0x01,"shift":0x02,"alt":0x04,"win":0x08,"rctrl":0x10,"rshift":0x20,"altgr":0x40 }

def PressKeys(link,text,seconds):                                               # Joined with +
    modifiers,codes = 0,[]
    for name in text.lower().split("+") if text != "+" else [ "shift","=" ]:
        if name in MODIFIERS:
            modifiers |= MODIFIERS[name]
        elif name in KEYS:
            codes.append(KEYS[name])
        else:
            raise ControlError("No key {0} : {1}".format(name," ".join(list(MODIFIERS) + list(KEYS))))
    link.Command("KEYS","{0:X}".format(modifiers),*([Hex(bytes(codes))] if codes else []))
    time.sleep(seconds)
    link.Command("KEYS","0")

#
#       Text, a key at a time, as on a US keyboard, which is what the machine takes it for.
#
SHIFTED = dict(zip('!@#$%^&*()_+{}|:"~<>?',"1234567890-=[]\\;'`,./"))

def TypeText(link,text):
    for c in text:
        name = { "\n":"enter"," ":"space","\t":"tab" }.get(c,SHIFTED.get(c,c.lower()))
        if name not in KEYS:
            raise ControlError("{0!r} can't be typed".format(c))
        shift = c in SHIFTED or c.isupper()
        link.Command("KEYS","2" if shift else "0",Hex(bytes([KEYS[name]])))
        time.sleep(0.025)
        link.Command("KEYS","0")
        time.sleep(0.02)

#
#       The display, as rows of red, green and blue bytes, and saved as a PNG.
#
def Rows(link):
    rows = []
    for y in range(int(link.Command("DISPLAY").split()[1],16)):
        reply = link.Command("LINE","{0:X}".format(y))
        if reply == "=":
            rows.append(rows[-1])
        else:
            rows.append(b"".join(bytes.fromhex(reply[i+3:i+9]) * int(reply[i:i+3],16) for i in range(0,len(reply),9)))
    return rows

def SavePNG(name,rows):
    def Chunk(kind,data):
        return struct.pack(">I",len(data)) + kind + data + struct.pack(">I",zlib.crc32(kind + data))
    with open(name,"wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + Chunk(b"IHDR",struct.pack(">IIBBBBB",len(rows[0]) // 3,len(rows),8,2,0,0,0)))
        f.write(Chunk(b"IDAT",zlib.compress(b"".join(b"\0" + r for r in rows))) + Chunk(b"IEND",b""))

# *******************************************************************************************
#
#                               How fast it goes, and what takes the time
#
# *******************************************************************************************

def Tasks(link):                                                                # name : (core, us since the last time)
    reply = link.Command("TASKS")
    tasks = {}
    for item in reply.split(",") if reply != "" else []:
        name,core,us = item.split(":")
        tasks[name] = (int(core),int(us,16))
    return tasks

def Measure(link,seconds):
    Tasks(link)
    time.sleep(seconds)
    tasks,us = Tasks(link),seconds * 1e6
    if not tasks: print("(The PC has no tasks.)")
    for core in (0,1,-1):
        for n in sorted((n for n in tasks if tasks[n][0] == core and tasks[n][1] * 1000 > us),key = lambda n: -tasks[n][1]):
            print("  {0:<12} : {1:<14} {2:5.1f}%".format("Core {0}".format(core) if core >= 0 else "Either core",
                  "idle" if n.startswith("IDLE") else n,tasks[n][1] * 100 / us))

# *******************************************************************************************
#
#                                           Commands
#
# *******************************************************************************************

#
#       Where one of the board's cores spends its time : a timer keeps the address being run, 4000 times a
#       second, and the compiler's addr2line says what each is.
#
def Profile(link,core1,lines):
    link.Command("PROFILE","FB","1" if core1 else "0")
    time.sleep(2.1)
    where = []
    while len(where) < 8192:
        some = link.Command("PROFILE","0","{0:X}".format(len(where))).split()
        if not some: break
        where += some
    here = os.path.dirname(os.path.abspath(__file__))
    elf = os.path.join(here,"..","lispm","build","board","p4","firmware.elf")
    tool = os.path.expanduser("~/.platformio/packages/toolchain-riscv32-esp/bin/riscv32-esp-elf-addr2line")
    different = sorted(set(where))
    out = subprocess.run([ tool,"-f","-e",elf ] + different,capture_output = True,text = True).stdout.split("\n")
    names = {}
    for i,a in enumerate(different):
        place = os.path.basename(out[i * 2 + 1].split(" ")[0])
        names[a] = place + "  " + out[i * 2] if lines else out[i * 2]
    counts = {}
    for a in where: counts[names[a]] = counts.get(names[a],0) + 1
    for name,count in sorted(counts.items(),key = lambda c:-c[1])[:40]:
        print("{0:5.1f}%  {1}".format(count * 100 / len(where),name))

def Progress(name,total):
    if total < CHUNK * 4 or not sys.stderr.isatty():
        return None
    def show(done):
        print("\r{0} : {1}%".format(name,done * 100 // max(1,total)),end = "",file = sys.stderr)
        if done >= total:
            print(file = sys.stderr)
    return show

def Main():
    parser = argparse.ArgumentParser(description = "Control the Lisp machine, on the board or on the PC.",
        formatter_class = argparse.RawDescriptionHelpFormatter,
        epilog = """commands:
  ls [dir]                      list the storage (SD card)
  get <file> [local]            copy a file from the storage
  put <local> ... [file|dir/]   copy a file to the storage, or several into a directory
  rm <file> ...                 delete files, or empty directories
  mv <old> <new>                rename a file
  mkdir <dir>                   make a directory

  sound                         what was played in the last 10ms
  network                       its state, and its address
  mouse <across> <down> [n]     move it ; buttons are 1 left, 2 right
  key <keys> ...                press keys, one after another. Those joined with + go together (ctrl+shift+a)
  type <text>                   type it : \\n is the Enter key, and @name a file's text
  display                       its size
  shot [local]                  save the display, as a PNG file (default shot.png)
  cores [seconds]               what each core is doing (default : 10 seconds)
  profile [core] [lines]        where the board's time goes, by function or line, over 2 seconds""")
    parser.add_argument("--port",help = "the board's port (default {0}), or tcp:host:port".format(DEFAULT_PORT))
    parser.add_argument("-r","--runtime",action = "store_true",help = "the PC version, at " + RUNTIME_PORT)
    parser.add_argument("-v","--verbose",action = "store_true",help = "show the commands sent")
    parser.add_argument("command",nargs = argparse.REMAINDER)
    args = parser.parse_args()
    if not args.command:
        parser.print_help()
        return 0
    link = Link(args.port or (RUNTIME_PORT if args.runtime else DEFAULT_PORT),args.verbose)
    try:
        Run(link,args.command,args)
    finally:
        link.Close()
    return 0

def Need(words,low,high,usage):
    if not low <= len(words) <= high:
        raise ControlError("usage : " + usage)

def Run(link,words,args):
    command,words = words[0].lower(),words[1:]
    storage = Storage(link)
    if command == "ls":
        Need(words,0,1,"ls [dir]")
        for name,isDirectory,size in storage.List(words[0] if words else "/"):
            print("{0:>10}  {1}".format("<dir>" if isDirectory else size,name))
    elif command == "get":
        Need(words,1,2,"get <file> [local]")
        data = storage.ReadAll(words[0])
        local = words[1] if len(words) > 1 else os.path.basename(words[0])
        open(local,"wb").write(data)
        print("{0} : {1} bytes".format(local,len(data)))
    elif command == "put":
        Need(words,1,999,"put <local> ... [file|dir/]")
        target = words.pop() if len(words) > 1 else ""
        if len(words) > 1 and not target.endswith("/"):
            raise ControlError("Several files go into a directory : end its name with /")
        for local in words:
            name = target + os.path.basename(local) if target == "" or target.endswith("/") else target
            data = open(local,"rb").read()
            storage.WriteAll(name,data,Progress(name,len(data)))
            print("{0} : {1} bytes".format(name,len(data)))
    elif command == "rm":
        Need(words,1,999,"rm <file> ...")
        for name in words:
            storage.Delete(name)
    elif command == "mv":
        Need(words,2,2,"mv <old> <new>")
        storage.Rename(words[0],words[1])
    elif command == "mkdir":
        Need(words,1,1,"mkdir <dir>")
        storage.MakeDirectory(words[0])
    elif command == "sound":
        Need(words,0,0,"sound")
        data = bytes.fromhex(link.Command("SOUND"))
        left = struct.unpack("<{0}h".format(len(data) // 2),data)[::2]
        middle = (max(left) + min(left)) / 2
        ups = [i for i in range(1,len(left)) if left[i - 1] < middle <= left[i]]
        print("{0} from top to bottom (of 65535)".format(max(left) - min(left)) +
              (", about {0:.0f}Hz".format(48000 * (len(ups) - 1) / (ups[-1] - ups[0])) if len(ups) > 1 else ""))
    elif command == "mouse":
        Need(words,2,3,"mouse <across> <down> [buttons]")
        link.Command("MOUSE",*[ "{0:X}".format(int(w) & 0xFFFF) for w in words ])
    elif command == "profile":
        Need(words,0,2,"profile [core] [lines]")
        Profile(link,"1" in words,"lines" in words)
    elif command == "network":
        Need(words,0,0,"network")
        state,address = (link.Command("NETWORK").split(" ",1) + [""])[:2]
        print(address or ("Off","Not working","No cable","No address yet","Ready")[int(state,16)])
    elif command == "key":
        Need(words,1,999,"key <keys> ...")
        for keys in words:
            PressKeys(link,keys,0.08)
            time.sleep(0.04)
    elif command == "type":
        Need(words,1,1,"type <text>")
        TypeText(link,open(words[0][1:]).read() if words[0].startswith("@") else words[0].replace("\\n","\n"))
    elif command == "shot":
        Need(words,0,1,"shot [local]")
        local = words[0] if words else "shot.png"
        SavePNG(local,Rows(link))
        print(local)
    elif command == "cores":
        Need(words,0,1,"cores [seconds]")
        Measure(link,float(words[0]) if words else 10)
    elif command == "display":
        Need(words,0,0,"display")
        print("{0} x {1}".format(*[ int(v,16) for v in link.Command("DISPLAY").split() ]))
    else:
        raise ControlError("Unknown command {0} (-h for the commands)".format(command))

if __name__ == "__main__":
    try:
        sys.exit(Main())
    except ControlError as e:
        print("Error :",e,file = sys.stderr)
        sys.exit(1)
    except ValueError as e:                                                     # (A count, speed or player.)
        print("Error : not a number :",e,file = sys.stderr)
        sys.exit(1)
    except (FileNotFoundError,PermissionError) as e:
        print("Error :",e,file = sys.stderr)
        sys.exit(1)

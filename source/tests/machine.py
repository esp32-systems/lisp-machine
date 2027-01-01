#!/usr/bin/env python3
# *******************************************************************************************
#
#       Name :      machine.py
#       Purpose :   A Lisp machine for a test to use : build/lispm with no window, or the board.
#       Date :      28th December 2026
#       Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
#
# *******************************************************************************************
#
#       Forms are sent as files, which a thread in the machine runs.
#
import os,subprocess,sys,tempfile,time

top = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)),"..",".."))

class Machine:
    def __init__(self,number,port = None,options = []):                         # number is a TCP port for the PC's. port is the board's
        self.folder = tempfile.TemporaryDirectory()
        self.port,self.number,self.options = port or "tcp:localhost:{0}".format(number),number,options
        self.isBoard,self.program = port is not None,None
        self.tests = self.wrong = 0
        os.makedirs(self.Path("card/lisp-machine"))
        self.Start()

    def Path(self,name): return os.path.join(self.folder.name,name)

    def Start(self):
        if not self.isBoard:
            environment = dict(os.environ,SDL_VIDEODRIVER = "dummy",SDL_AUDIODRIVER = "dummy")
            command = [ os.path.join(top,"build","lispm"),"-headless","-first","-storage",self.Path("card"),"-control",str(self.number) ] + self.options
            self.program = subprocess.Popen(command,env = environment,stdout = subprocess.DEVNULL,stderr = subprocess.DEVNULL)
            time.sleep(2)
        self.Control("type",'(start-thread (lambda () (loop (when (probe-file "/software/lisp-machine/ask") (ignore-errors (load "/software/lisp-machine/ask")) (delete-file "/software/lisp-machine/ask")) (sleep 0.02))))\\n')
        time.sleep(0.5)

    def Stop(self):
        if self.program is not None: self.program.terminate();self.program.wait()
        self.program = None

    def Control(self,*words):
        command = [ sys.executable,os.path.join(top,"source","scripts","control.py"),"--port",self.port ] + list(words)
        return subprocess.run(command,check = True,capture_output = True,text = True).stdout

    def Run(self,form):                                                         # Returns when it is done
        with open(self.Path("ask"),"w") as f: f.write(form + "\n")
        self.Control("put",self.Path("ask"),"/software/lisp-machine/ask.new")
        self.Control("mv","/software/lisp-machine/ask.new","/software/lisp-machine/ask")
        for i in range(100):
            if "ask" not in self.Control("ls","/software/lisp-machine").split(): return
            time.sleep(0.05)

    def Value(self,form):                                                       # What it gives, as it is printed. An error's words, if there is one
        self.Run('(let ((v (handler-case {0} (error (c) (report c))))) (with-open-file (s "/software/lisp-machine/value" :direction :output) (prin1 v s) (terpri s)))'.format(form))
        try: self.Control("get","/software/lisp-machine/value",self.Path("got"))
        except subprocess.CalledProcessError: return "(nothing)"
        self.Control("rm","/software/lisp-machine/value")
        with open(self.Path("got"),encoding = "latin-1") as f: return f.read().strip()

    def Check(self,what,got,right):
        self.tests += 1
        if got != right: self.wrong += 1;print("Wrong : {0} is {1!r}, and should be {2!r}".format(what,got,right))

    def Finish(self,name):
        print("{0} : {1} tests, {2} wrong".format(name,self.tests,self.wrong))
        sys.exit(self.wrong != 0)

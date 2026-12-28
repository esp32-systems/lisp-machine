#!/usr/bin/env python3
# *******************************************************************************************
#
#       Name :      run.py
#       Purpose :   Test the sound functions of Lisp : what comes out is measured.
#       Date :      28th December 2026
#       Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
#
# *******************************************************************************************
#
#       python3 run.py [port]       port is the board's, or build/lispm is run with no window
#
#       The synthesiser has a test of its own, which is stricter : source/components/sound/test
#
import importlib.util,math,os,struct,subprocess,sys,tempfile,time

top = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)),"..","..",".."))
control = [sys.executable,os.path.join(top,"source","scripts","control.py")]
port = sys.argv[1] if len(sys.argv) > 1 else "tcp:localhost:6732"

def Control(*words): return subprocess.run(control + ["--port",port] + list(words),check = True,capture_output = True,text = True).stdout
def Run(form):                                                                  # Send it as a file, which a thread there runs, as typing is slow
    open(os.path.join(storage,"ask"),"w").write(form + "\n")
    Control("put",os.path.join(storage,"ask"),"/lispm/ask.new");Control("mv","/lispm/ask.new","/lispm/ask")
    for i in range(50):
        if "ask" not in Control("ls","/lispm").split(): return
        time.sleep(0.05)

tests = wrong = 0
def Check(what,got,right):
    global tests,wrong
    tests += 1
    if got != right: wrong += 1;print("Wrong : {0} is {1!r}, and should be {2!r}".format(what,got,right))

def Value(form):                                                                # What a form gives, by way of a file
    Run('(let ((v (handler-case {0} (error (c) (report c))))) (with-open-file (s "/lispm/value" :direction :output) (prin1 v s) (terpri s)))'.format(form.replace("\n"," ")))
    for i in range(100):
        time.sleep(0.1)
        try: Control("get","/lispm/value",os.path.join(storage,"got"))
        except subprocess.CalledProcessError: continue
        text = open(os.path.join(storage,"got"),encoding = "latin-1").read()
        if text.endswith("\n"): Control("rm","/lispm/value");return text.strip()
    return "(nothing)"

def Loud(): return int(Control("sound").split()[0])

with tempfile.TemporaryDirectory() as storage:
    os.makedirs(os.path.join(storage,"card","lispm"))
    machine = None
    if len(sys.argv) < 2:
        environment = dict(os.environ,SDL_VIDEODRIVER = "dummy",SDL_AUDIODRIVER = "dummy")
        machine = subprocess.Popen([os.path.join(top,"build","lispm"),"-headless","-first","-storage",os.path.join(storage,"card"),"-control","6732"],env = environment,stdout = subprocess.DEVNULL,stderr = subprocess.DEVNULL)
        time.sleep(2)
    try:
        Control("type",'(start-thread (lambda () (loop (when (probe-file "/lispm/ask") (ignore-errors (load "/lispm/ask")) (delete-file "/lispm/ask")) (sleep 0.02))))\\n')
        time.sleep(0.5)
        Check("pitches",Value("(mapcar #'pitch '(c4 a4 \"bb3\" \"f#5\" 60 c0))"),"(60 69 58 78 60 12)")
        Check("not a pitch",Value("(pitch 'h4)"),'"that isn\'t a pitch : H4"')
        Check("hertz",Value("(mapcar (lambda (x) (round (frequency x))) '(a4 c4 a3 c8))"),"(440 262 220 4186)")
        Check("quiet",Loud(),0)
        for sound in (":sine",":triangle",":sawtooth",":square",":noise"):
            Run("(play-note 'a4 3 :sound {0} :volume 1)".format(sound));time.sleep(0.5)
            Check(sound,Loud() > 8000,True)
            Run("(silence)");time.sleep(0.3)
            Check("silence",Loud(),0)
        data = b"".join(struct.pack("<hh",int(12000 * math.sin(2 * math.pi * 600 * i / 16000)),0) for i in range(16000))
        wav = os.path.join(storage,"tone.wav")
        open(wav,"wb").write(b"RIFF" + struct.pack("<I",44 + len(data)) + b"WAVELIST" + struct.pack("<I",3) + b"abc\0" + b"fmt " + struct.pack("<IHHIIHH",16,1,2,16000,64000,4,16) + b"data" + struct.pack("<I",len(data)) + data)
        Control("put",wav,"/lispm/tone.wav")
        Check("a WAV file",Value('(sound-rate (load-sound "/lispm/tone.wav" :tone))'),"16000")
        Run("(play-sound :tone)");time.sleep(0.4);Check("a recording",Loud() > 3000,True)
        time.sleep(1.2);Check("which ends",Loud(),0)
        Check("a file that isn't one",Value('(progn (write-file "/lispm/no.wav" "nothing") (load-sound "/lispm/no.wav"))'),'"that isn\'t a WAV file : \\"/lispm/no.wav\\""')
        Check("a wave",Value("(sound-name (make-wave :flat (lambda (x) (if (< x 0.5) 0.5 -0.5))))"),":FLAT")
        Run("(play-note 60 3 :sound :flat)");time.sleep(0.5);Check("which plays",Loud() > 3000,True)
        Check("no such sound",Value("(play-note 60 1 :sound :none)"),'"there is no such sound :NONE"')
        Run("(silence)")
        Check("how long a tune is",Value("(let ((n (- (play-tune '(c4 (e4 2) (nil 1) ((c4 e4 g4) 4)) :tempo 240 :sound :square) (sound-time)))) (and (> n 1.9) (< n 2.1)))"),"T")
        Check("one with more notes than can wait",Value("(let ((l nil)) (silence) (dotimes (i 600) (push '(60 0.02) l)) (> (- (play-tune l :tempo 120) (sound-time)) 1))"),"T")
        Run("(silence)")
        for name in ("tone.wav","no.wav"): Control("rm","/lispm/" + name)
    finally:
        if machine is not None: machine.terminate()
print("Sound : {0} tests, {1} wrong".format(tests,wrong))
sys.exit(wrong != 0)

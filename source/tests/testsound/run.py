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
import math,os,struct,sys,time
sys.path.insert(0,os.path.join(os.path.dirname(os.path.abspath(__file__)),".."))
from machine import Machine

m = Machine(6732,sys.argv[1] if len(sys.argv) > 1 else None)
def Loud(): return int(m.Control("sound").split()[0])

try:
    m.Check("pitches",m.Value("(mapcar #'pitch '(c4 a4 \"bb3\" \"f#5\" 60 c0))"),"(60 69 58 78 60 12)")
    m.Check("not a pitch",m.Value("(pitch 'h4)"),'"that isn\'t a pitch : H4"')
    m.Check("hertz",m.Value("(mapcar (lambda (x) (round (frequency x))) '(a4 c4 a3 c8))"),"(440 262 220 4186)")
    m.Check("quiet",Loud(),0)
    for sound in (":sine",":triangle",":sawtooth",":square",":noise"):
        m.Run("(play-note 'a4 3 :sound {0} :volume 1)".format(sound));time.sleep(0.5)
        m.Check(sound,Loud() > 8000,True)
        m.Run("(silence)");time.sleep(0.3)
        m.Check("silence",Loud(),0)
    data = b"".join(struct.pack("<hh",int(12000 * math.sin(2 * math.pi * 600 * i / 16000)),0) for i in range(16000))
    wav = m.Path("tone.wav")
    open(wav,"wb").write(b"RIFF" + struct.pack("<I",44 + len(data)) + b"WAVELIST" + struct.pack("<I",3) + b"abc\0" + b"fmt " + struct.pack("<IHHIIHH",16,1,2,16000,64000,4,16) + b"data" + struct.pack("<I",len(data)) + data)
    m.Control("put",wav,"/software/lisp-machine/tone.wav")
    m.Check("a WAV file",m.Value('(sound-rate (load-sound "/software/lisp-machine/tone.wav" :tone))'),"16000")
    m.Run("(play-sound :tone)");time.sleep(0.4);m.Check("a recording",Loud() > 3000,True)
    time.sleep(1.2);m.Check("which ends",Loud(),0)
    m.Check("a file that isn't one",m.Value('(progn (write-file "/software/lisp-machine/no.wav" "nothing") (load-sound "/software/lisp-machine/no.wav"))'),'"that isn\'t a WAV file : \\"/software/lisp-machine/no.wav\\""')
    m.Check("a wave",m.Value("(sound-name (make-wave :flat (lambda (x) (if (< x 0.5) 0.5 -0.5))))"),":FLAT")
    m.Run("(play-note 60 3 :sound :flat)");time.sleep(0.5);m.Check("which plays",Loud() > 3000,True)
    m.Check("no such sound",m.Value("(play-note 60 1 :sound :none)"),'"there is no such sound :NONE"')
    m.Run("(silence)")
    m.Check("how long a tune is",m.Value("(let ((n (- (play-tune '(c4 (e4 2) (nil 1) ((c4 e4 g4) 4)) :tempo 240 :sound :square) (sound-time)))) (and (> n 1.9) (< n 2.1)))"),"T")
    m.Check("one with more notes than can wait",m.Value("(let ((l nil)) (silence) (dotimes (i 600) (push '(60 0.02) l)) (> (- (play-tune l :tempo 120) (sound-time)) 1))"),"T")
    m.Run("(silence)")
    for name in ("tone.wav","no.wav"): m.Control("rm","/software/lisp-machine/" + name)
finally:
    m.Stop()
m.Finish("Sound")

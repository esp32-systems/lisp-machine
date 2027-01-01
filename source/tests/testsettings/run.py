#!/usr/bin/env python3
# *******************************************************************************************
#
#       Name :      run.py
#       Purpose :   Test the settings, the menu, and UEXT's serial port.
#       Date :      28th December 2026
#       Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
#
# *******************************************************************************************
#
#       python3 run.py              on the PC. It starts the machine again, to see that they are kept
#
import os,socket,sys,time
sys.path.insert(0,os.path.join(os.path.dirname(os.path.abspath(__file__)),".."))
from machine import Machine

m = Machine(6733,options = [ "-uart" ])
try:
    m.Check("the size",m.Control("display").strip(),"1280 x 720")
    m.Check("the first ones",m.Value("(mapcar #'setting '(:volume :keyboard :colours :zone :display))"),'(70 :US :BLUE "UK" "1280x720")')
    m.Check("one of its own",m.Value("(progn (change-setting :mine '(1 \"two\")) (setting :mine))"),'(1 "two")')
    m.Check("no such colours",m.Value("(change-setting :colours :pink)"),'"there are no such colours :PINK"')
    m.Check("no such zone",m.Value('(change-setting :zone "Mars")'),'"there is no such time zone \\"Mars\\""')
    m.Check("and it isn't changed",m.Value("(setting :colours)"),":BLUE")
    m.Run("(defun shifted (shift) (let ((old *keyboard*)) (list (char (cadr old) 27) (char (cadddr old) 7) (length (cadr old)) (length (cadddr old)))))")
    m.Check("a US keyboard",m.Value("(shifted t)"),"(#\\@ #\\\" 36 12)")
    m.Run("(change-setting :keyboard :uk)")
    m.Check("a UK keyboard",m.Value("(shifted t)"),"(#\\\" #\\@ 36 12)")
    m.Control("key","ctrl+f11")                                                    # By the menu : Settings, then Volume, then 30
    m.Control("key","down","down","down","down","down","enter")
    m.Control("key","down","enter")
    m.Control("key","down","down","enter")
    time.sleep(0.3)
    m.Check("the menu",m.Value("(setting :volume)"),"30")
    m.Run('(change-setting :display "1024x768")')
    m.Stop();m.Start()
    m.Check("the size after a restart",m.Control("display").strip(),"1024 x 768")
    m.Check("the others",m.Value("(mapcar #'setting '(:volume :keyboard :mine))"),'(30 :UK (1 "two"))')
    m.Check("which are used",m.Value("(char (cadr *keyboard*) 27)"),'#\\"')
    m.Control("type",'(defvar *long* "' + "abcdefghij" * 60 + '")\\n')              # Every one of them has to get there
    m.Check("typing quickly",m.Value('(let ((n 0)) (dotimes (i 60 n) (when (string= (subseq *long* (* i 10) (+ (* i 10) 10)) "abcdefghij") (setq n (+ n 1)))))'),"60")
    #
    #       The serial port, which is a TCP port here
    #
    other = socket.create_connection(("127.0.0.1",6511),timeout = 5)
    m.Check("a serial port",m.Value("(progn (defvar *port* (open-serial 9600)) (format *port* \"hello ~d~%\" 42) (stream-name *port*))"),'"Serial"')
    time.sleep(0.2)
    m.Check("what was sent",other.recv(100),b"hello 42\n")
    other.sendall(b"one\r\ntwo\n\xff\x00\x80")
    m.Check("lines from it",m.Value("(list (read-line *port*) (read-line *port*))"),'("one" "two")')
    other.sendall(b"\x01\xff")
    m.Check("a big one",m.Value("(progn (serial-send (make-string 20000)) t)"),"T")
    got = b""
    while len(got) < 20000: got += other.recv(65536)
    m.Check("which all came",len(got),20000)
    m.Check("there is no I2C",m.Value("(i2c-devices)"),'"only the board has a UEXT connector"')
    m.Check("a wrong parity",m.Value("(open-serial 9600 :parity :some)"),'"that isn\'t a parity : :SOME"')
finally:
    m.Stop()
m.Finish("Settings and UEXT")

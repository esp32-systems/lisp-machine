#!/usr/bin/env python3
# *******************************************************************************************
#
#       Name :      run.py
#       Purpose :   Test the internet functions, with servers of our own on this PC.
#       Date :      28th December 2026
#       Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
#
# *******************************************************************************************
#
#       python3 run.py          Nothing outside this PC is used.
#
#       build/lispm runs with no window, is given a program that writes what happened to a file, and that is compared.
#
import http.server,os,socketserver,subprocess,sys,tempfile,threading,time

top = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)),"..","..",".."))
BIG = bytes((i * 7 + i // 251) % 256 for i in range(300000))

class Pages(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/slow": time.sleep(1)
        body = {"/hello":b"Hello from a page\n","/big":BIG,"/slow":b"late","/empty":b""}.get(self.path)
        if self.path == "/moved": self.send_response(302);self.send_header("Location","/hello");self.end_headers();return
        self.send_response(200 if body is not None else 404)
        self.send_header("Content-Length",str(len(body or b"")));self.end_headers()
        self.wfile.write(body or b"")
    def log_message(self,*unused): pass

class Echo(socketserver.StreamRequestHandler):                                  # What it is told, backwards
    def handle(self):
        self.wfile.write(b"ready\r\n")
        for line in self.rfile:
            line = line.strip()
            if line == b"bye": self.wfile.write(b"no end of line");return
            self.wfile.write(line[::-1] + b"\r\n")

socketserver.ThreadingTCPServer.allow_reuse_address = True
pages = http.server.ThreadingHTTPServer(("127.0.0.1",0),Pages);echo = socketserver.ThreadingTCPServer(("127.0.0.1",0),Echo)
for s in (pages,echo): threading.Thread(target = s.serve_forever,daemon = True).start()
web = "http://127.0.0.1:{0}".format(pages.server_address[1]);port = echo.server_address[1]

TESTS = [                                                                       # What to run, and what it should be
    ('(fetch "%s/hello")' % web,'"Hello from a page\n"'),
    ('(fetch "%s/moved")' % web,'"Hello from a page\n"'),
    ('(fetch "%s/empty")' % web,'""'),
    ('(let ((s (fetch "%s/big")) (n 0)) (dotimes (i (length s)) (setq n (mod (+ (* n 31) (char-code (char s i))) 65521))) (list (length s) n))' % web,None),
    ('(fetch-file "%s/hello" "/software/lisp-machine/page.txt")' % web,'18'),
    ('(read-file "/software/lisp-machine/page.txt")','"Hello from a page\n"'),
    ('(handler-case (fetch "%s/nothing") (network-error (c) (subseq (report c) 0 18)))' % web,'"it can\'t be found :"'[:19] + '"'),
    ('(handler-case (fetch "http://127.0.0.1:1/") (network-error () "refused"))','"refused"'),
    ('(let ((n 0)) (let ((x (start-thread (lambda () (fetch "%s/slow"))))) (%%while (thread-id x) (incf n) (sleep 0.01)) (list (thread-result x) (> n 20))))' % web,'("late" T)'),
    ('(with-open-stream (s (open-connection "127.0.0.1" %d)) (let ((a (read-line s))) (format s "abc~%%") (let ((b (read-line s))) (princ "xy" s) (princ "z" s) (terpri s) (let ((c (read-line s))) (format s "bye~%%") (list a b c (read-line s) (read-line s nil :end))))))' % port,'("ready" "cba" "zyx" "no end of line" :END)'),
    ('(handler-case (open-connection "127.0.0.1" 1) (network-error () "refused"))','"refused"'),
    ('(let ((l nil)) (dotimes (i 30) (push (length (fetch "%s/hello")) l)) (apply #\'+ l))' % web,'540'),
    ('(multiple-value-list (%date-of 0))','(1 1 1970)'),('(multiple-value-list (%date-of 11016))','(29 2 2000)'),('(multiple-value-list (%date-of 20815))','(28 12 2026)'),
    ('(car (multiple-value-list (network-state)))',':READY'),
]
n = 0
for b in BIG: n = (n * 31 + b) % 65521
TESTS[3] = (TESTS[3][0],"({0} {1})".format(len(BIG),n))

wrong = 0
with tempfile.TemporaryDirectory() as storage:
    os.makedirs(os.path.join(storage,"software/lisp-machine"))
    program = "".join('(let ((v (handler-case {0} (error (c) (report c))))) (with-open-file (s "/software/lisp-machine/{1}" :direction :output) (prin1 v s)))\n'.format(f,i) for i,(f,_) in enumerate(TESTS))
    program += '(with-open-file (s "/software/lisp-machine/time" :direction :output) (print (get-universal-time) s) (print (multiple-value-list (date-and-time)) s))\n'
    open(os.path.join(storage,"software/lisp-machine","test.lisp"),"w").write(program)
    environment = dict(os.environ,SDL_VIDEODRIVER = "dummy",SDL_AUDIODRIVER = "dummy")
    machine = subprocess.Popen([os.path.join(top,"build","lispm"),"-headless","-first","-storage",storage,"-control","6731"],env = environment,stdout = subprocess.DEVNULL,stderr = subprocess.DEVNULL)
    try:
        time.sleep(2)
        subprocess.run([sys.executable,os.path.join(top,"source","scripts","control.py"),"--port","tcp:localhost:6731","type",'(load "/software/lisp-machine/test.lisp")\\n'],check = True)
        last = os.path.join(storage,"software/lisp-machine","time")
        for i in range(400):
            if os.path.exists(last) and os.path.getsize(last) > 10: break
            time.sleep(0.1)
        for i,(form,right) in enumerate(TESTS):
            name = os.path.join(storage,"software/lisp-machine",str(i))
            got = open(name,encoding = "latin-1").read() if os.path.exists(name) else "(nothing)"
            if got != right: wrong += 1;print("Wrong : {0}\n   {1!r}\n   and should be {2!r}".format(form,got,right))
        text = open(last).read().split("\n") if os.path.exists(last) else ["","0",""]
        now = time.localtime()
        there = [l for l in text if l.strip()]
        if abs(int(there[0]) - 2208988800 - time.time()) > 60 or not there[1].startswith("(({0} {1} {2})".format(now.tm_year,now.tm_mon,now.tm_mday)): wrong += 1;print("Wrong time :",text)
    finally:
        machine.terminate()
print("Internet : {0} tests, {1} wrong".format(len(TESTS) + 1,wrong))
sys.exit(wrong != 0)

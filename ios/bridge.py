#!/usr/bin/python3 -I
# phone2's debug bridge: the simulator's stand-in for ssh. Each connection's first line is a
# command in base64; it runs with sh -c under a scratch HOME, its output streamed back and the
# connection's bytes fed to its input, as an ssh exec channel would.
import base64, os, socket, subprocess, sys, threading
port, home, path = int(sys.argv[1]), sys.argv[2], sys.argv[3]
def serve(conn):
    f = conn.makefile('rb')
    try:
        cmd = base64.b64decode(f.readline().strip()).decode()
    except Exception:
        conn.close(); return
    env = {'HOME': home, 'PATH': path + ':/usr/bin:/bin:/usr/sbin:/sbin', 'LANG': 'en_US.UTF-8', 'USER': os.environ.get('USER', ''), 'TERM': 'dumb'}
    p = subprocess.Popen(['/bin/sh', '-c', cmd], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=env, cwd=home)
    def up():
        try:
            while True:
                b = f.read1(65536)
                if not b: break
                p.stdin.write(b); p.stdin.flush()
        except Exception: pass
        try: p.stdin.close()
        except Exception: pass
    threading.Thread(target=up, daemon=True).start()
    try:
        while True:
            b = p.stdout.read1(65536)
            if not b: break
            conn.sendall(b)
    except Exception:
        p.kill()
    p.wait()
    try: conn.shutdown(socket.SHUT_WR)
    except Exception: pass
    conn.close()
s = socket.socket(); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
s.bind(('127.0.0.1', port)); s.listen(16)
while True:
    c, _ = s.accept()
    threading.Thread(target=serve, args=(c,), daemon=True).start()

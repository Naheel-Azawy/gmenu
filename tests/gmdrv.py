import subprocess, os, sys, time, select, threading, queue
class GM:
    def __init__(self, *args, env=None):
        e = dict(os.environ); e['DISPLAY']=':99'
        if env: e.update(env)
        self.p = subprocess.Popen(['/home/claude/work4/build/gmenu','--server','--nofloating','--solid','-d','900x600',*args],
            stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE, env=e, text=True, bufsize=1)
        self.q = queue.Queue()
        threading.Thread(target=self._rd, daemon=True).start()
        threading.Thread(target=self._er, daemon=True).start()
        self.errs=[]
        self.view=0
    def _er(self):
        for l in self.p.stderr: self.errs.append(l.rstrip())
    def _rd(self):
        f=self.p.stdout
        while True:
            h=f.readline()
            if not h: self.q.put(None); return
            parts=h.split()
            if not parts or parts[0]!='EVENT': continue
            query=f.readline().rstrip('\n')
            n=int(parts[5]); vals=[f.readline().rstrip('\n') for _ in range(n)]
            self.q.put(dict(ev=parts[1],view=int(parts[2]),key=parts[3],focus=int(parts[4]),query=query,vals=vals))
    def send(self,*lines):
        self.p.stdin.write("\n".join(lines)+"\n"); self.p.stdin.flush()
    def view_(self, items, sets=None, binds=(), layout=None, raw=True):
        self.view+=1
        b=f":: cmd=begin view={self.view}" + (f" layout={layout}" if layout else "")
        L=[b]
        if sets:
            for k,v in sets.items(): L.append(f':: cmd=set {k}="{v}"')
        for k,a in binds: L.append(f":: cmd=bind key={k} do={a}")
        L.append(":: cmd=items-begin end=__END__"); L+=items; L.append("__END__"); L.append(":: cmd=commit")
        self.send(*L); return self.view
    def ev(self,timeout=5):
        try: return self.q.get(timeout=timeout)
        except queue.Empty: return 'TIMEOUT'
    def key(self,*k):
        for x in k:
            subprocess.run(['xdotool','key','--delay','40',x],env={**os.environ,'DISPLAY':':99'}); time.sleep(0.12)
    def typ(self,t):
        subprocess.run(['xdotool','type','--delay','40',t],env={**os.environ,'DISPLAY':':99'}); time.sleep(0.2)
    def shot(self,path):
        subprocess.run(['import','-window','root',path],env={**os.environ,'DISPLAY':':99'})
    def close(self):
        try: self.send(":: cmd=exit")
        except Exception: pass
        try: self.p.wait(3)
        except Exception: self.p.kill()

from gmdrv import *
import tempfile
(pgrep:=subprocess.run(['pgrep','Xvfb'],capture_output=True)).returncode or None
g=GM()
time.sleep(1.2)
g.view_([f"item{i}" for i in range(30)], sets={'prompt':'Pick> ','header':'My header'}, binds=[('ctrl-c','emit'),('f5','emit')])
time.sleep(1.0)
g.shot('/tmp/t1_a.png')
g.key('Down','Down'); g.key('Return')
print("accept:", g.ev())
# stale-guard: keys while awaiting are ignored
g.key('Down','Return')
print("while awaiting (expect TIMEOUT):", g.ev(1))
# next view
g.view_([f"second{i}" for i in range(5)], sets={'query':'sec'})
time.sleep(0.6)
g.typ('ond3')
g.key('ctrl+c')
print("ctrl-c:", g.ev())
g.view_(["a","b","c"], binds=[('esc','abort')])
time.sleep(0.5)
g.key('Escape'); print("esc:", g.ev())
print("stderr:", g.errs)
g.close()

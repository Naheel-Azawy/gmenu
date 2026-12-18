# phase 3.1: resizable preview pane, persisted via --state-key
from gmdrv import *
import json, shutil
X=lambda *a: subprocess.run(['xdotool']+list(a),env={**os.environ,'DISPLAY':':99'})
shutil.rmtree('/tmp/st',ignore_errors=True)
env={'XDG_STATE_HOME':'/tmp/st'}
res=[]
def check(n,c): res.append(c); print('PASS' if c else 'FAIL',n)
def run(shot):
    g=GM('--state-key','t14',env=env); time.sleep(1.5)
    g.view_([f"item{i}" for i in range(30)], sets={'preview':'echo hi {}'}); time.sleep(1.5)
    return g
g=run(None); g.shot('/tmp/p0.png')
X('mousemove','450','300','mousedown','1','mousemove','550','300','mousemove','650','300','mouseup','1'); time.sleep(0.8)
g.shot('/tmp/p1.png'); g.close(); time.sleep(0.5)
f='/tmp/st/gmenu/t14.json'; ok=os.path.exists(f); check('state file written',ok)
d=json.load(open(f)) if ok else {}; print(d)
check('preview width ~250', 200<=d.get('preview-w',0)<=300)
g=run(None); g.shot('/tmp/p2.png'); g.close()
print('ALL PASS' if all(res) else 'SOME FAIL')

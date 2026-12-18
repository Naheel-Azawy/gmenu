# phase 5.1: --aux channel: progress rows, cancel, inject, marks
from gmdrv import *
from PIL import Image
X=lambda *a: subprocess.run(['xdotool']+list(a),env={**os.environ,'DISPLAY':':99'})
res=[]
def check(n,c,extra=''): res.append(c); print('PASS' if c else 'FAIL',n,extra)
AUX='/tmp/t24.aux'
if os.path.exists(AUX): os.remove(AUX)
os.mkfifo(AUX)
g=GM('--aux',AUX); time.sleep(1.5)
def aux(*lines):
    with open(AUX,'w') as f: f.write("\n".join(lines)+"\n")
g.view_(['a','b','c','d'], sets={'multi':'true','chrome':'x'}); time.sleep(1.0)
g.send(':: cmd=bind key=ctrl-c do=emit', ':: cmd=bind key=ctrl-a do=select-all')
g.shot('/tmp/j0.png')
aux(':: cmd=progress id=J1 label="Copying 3 items" text="file.txt" value=0.4 cancel=true')
time.sleep(0.8); g.shot('/tmp/j1.png')
d=Image.open('/tmp/j0.png').convert('L'); e=Image.open('/tmp/j1.png').convert('L')
from PIL import ImageChops
check('a progress row appears', ImageChops.difference(d,e).getbbox() is not None)
aux(':: cmd=progress id=J2 label="Deleting" value=-1')
time.sleep(0.5)
# cancel button of the first row: the right end of the bar, find by the event
import re
ev=None
for y in range(420,600,6):
    for x in (868,862):
        X('mousemove',str(x),str(y),'click','1'); 
    ev=g.ev(0.15)
    if ev!='TIMEOUT': break
check('cancel button sends job-cancel', ev!='TIMEOUT' and ev['key']=='job-cancel:J1', ev)
aux(':: cmd=progress-end id=J1', ':: cmd=progress-end id=J2'); time.sleep(0.6); g.shot('/tmp/j2.png')
f=Image.open('/tmp/j2.png').convert('L')
check('rows go away at the end', ImageChops.difference(d.crop((0,420,900,600)),f.crop((0,420,900,600))).getbbox() is None)
# inject: cursor first, then the marks; no need to answer
g.key('ctrl+a'); time.sleep(0.3)
aux(':: cmd=inject key=job-done:J1'); ev=g.ev(2)
check('inject event with cursor and marks', ev!='TIMEOUT' and ev['key']=='job-done:J1' and ev['vals'][0]=='a' and ev['vals'][1:]==['a','b','c','d'], ev)
g.key('ctrl+c'); ev=g.ev(2)
check('window still takes keys after an inject (not waiting)', ev!='TIMEOUT' and ev['key']=='ctrl-c', ev)
# marks again after a rebuild
g.send(':: cmd=begin view=50', ':: cmd=set multi=true', ':: cmd=marks-begin end=__M__', 'b', 'c', '__M__', ':: cmd=items-begin end=__E__', 'a','b','c','d','__E__', ':: cmd=commit')
time.sleep(1.0); g.send(':: cmd=bind key=ctrl-c do=emit'); g.key('ctrl+c'); ev=g.ev(2)
check('marks-begin marks the values again', ev!='TIMEOUT' and ev['vals']==['b','c'], ev)
g.close()
print('ALL PASS' if all(res) else 'SOME FAIL')

# phase 4.2/4.5: conditional binds, mouse keys, layout/sort/zoom actions
from gmdrv import *
import json, shutil
X=lambda *a: subprocess.run(['xdotool']+list(a),env={**os.environ,'DISPLAY':':99'})
shutil.rmtree('/tmp/st',ignore_errors=True)
res=[]
def check(n,c,extra=''): res.append(c); print('PASS' if c else 'FAIL',n,extra)
os.makedirs('/tmp/gmt4/dir',exist_ok=True)
for f in ('a.txt','b.zip','c.png'): open('/tmp/gmt4/'+f,'w').write('x'*(3 if f=='a.txt' else 10 if f=='b.zip' else 1))
g=GM('--state-key','t18',env={'XDG_STATE_HOME':'/tmp/st'}); time.sleep(1.5)
def fresh(extra=()):
    g.view_(['dir','a.txt','b.zip','c.png'], sets={'multi':'true','base':'/tmp/gmt4','fileicons':'true','columns':'Name:1;Size:@size','delim':'tab'},
        binds=[('ctrl-a','select-all'),('ctrl-c','emit'),('ctrl-down','sort:1:desc'),('ctrl-up','sort:1'),('ctrl-r','sort-reverse'),('f6','layout-detail'),('f7','layout-list')]+list(extra)); time.sleep(1.2)
# when binds: x only for files (cursor on dir at first)
g.send(':: cmd=bind key=x do=emit when=file')
fresh(); g.send(':: cmd=bind key=x do=emit when=file'); time.sleep(0.3)
g.key('x'); check('x not bound for a dir under the cursor', g.ev(1.2)=='TIMEOUT')
g.key('Right','x'); e=g.ev(2); check('x fires on a file', e!='TIMEOUT' and e['key']=='x' and e['vals']==['a.txt'], e)
# two bindings, first that holds wins
fresh(); g.send(':: cmd=bind key=y do=emit when=dir',':: cmd=bind key=y do=first'); time.sleep(0.3)
g.key('Right','y'); time.sleep(0.4); g.key('ctrl+c'); e=g.ev(2); check('fallback binding runs (cursor back to first)', e!='TIMEOUT' and e['vals']==['dir'], e)
# mouse keys
fresh(); g.send(':: cmd=bind key=mouse-2 do=emit'); time.sleep(0.3)
X('mousemove','192','130','click','2'); e=g.ev(2); check('middle click: key mouse-2 on that item', e!='TIMEOUT' and e['key']=='mouse-2' and e['vals']==['a.txt'], e)
fresh(); g.send(':: cmd=bind key=mouse-9 do=emit'); time.sleep(0.3)
X('mousemove','500','300','click','9'); e=g.ev(2); check('button 9: key mouse-9', e!='TIMEOUT' and e['key']=='mouse-9', e)
# sort actions (order shows in select-all values)
fresh(); g.key('ctrl+a','ctrl+Down'); time.sleep(0.4); g.key('ctrl+a','ctrl+c'); e=g.ev(2)
check('sort:1:desc', e!='TIMEOUT' and e['vals']==['dir','c.png','b.zip','a.txt'] or e['vals']==['c.png','b.zip','a.txt','dir'], e)
g.key('ctrl+r'); time.sleep(0.4); g.key('ctrl+c'); e=g.ev(2); print(e['vals'] if e!='TIMEOUT' else e)
# zoom
fresh(); g.key('ctrl+plus'); time.sleep(0.6); g.key('ctrl+plus'); time.sleep(0.6)
g.shot('/tmp/z1.png')
X('keydown','ctrl','click','5','keyup','ctrl'); time.sleep(0.6); g.shot('/tmp/z2.png')
g.key('F6'); time.sleep(0.8); g.shot('/tmp/z3.png')
g.key('ctrl+0'); time.sleep(0.6)
g.close(); time.sleep(0.5)
d=json.load(open('/tmp/st/gmenu/t18.json')); print(d)
check('layout persisted', d.get('layout')==3)
check('sort persisted', d.get('sort-col')==1)
print('ALL PASS' if all(res) else 'SOME FAIL')

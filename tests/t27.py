# phase 6.1: drag and drop
from gmdrv import *
import shutil
res=[]
def check(n,c,extra=''): res.append(c); print('PASS' if c else 'FAIL',n,extra)
X=lambda *a: subprocess.run(['xdotool']+list(a),env={**os.environ,'DISPLAY':':99'})
shutil.rmtree('/tmp/t27',ignore_errors=True); os.makedirs('/tmp/t27/dir'); os.makedirs('/tmp/t27/dir2')
for n in ['a.txt','b.txt']: open('/tmp/t27/'+n,'w').write('x')
def drag(x1,y1,x2,y2,ctrl=False):
    x1=min(x1,50)  # a drag starts on the name (beside it draws a rectangle)
    X('mousemove',str(x1),str(y1)); time.sleep(0.3); X('mousedown','1'); time.sleep(0.2)
    for i in range(1,11):
        X('mousemove',str(x1+(x2-x1)*i//10),str(y1+(y2-y1)*i//10)); time.sleep(0.08)
    if ctrl: X('keydown','ctrl'); time.sleep(0.2)
    X('mousemove',str(x2+1),str(y2+1)); time.sleep(0.4); X('mouseup','1')
    if ctrl: X('keyup','ctrl')
    time.sleep(0.8)
g=GM('--server','--layout','list','--isize','24'); time.sleep(1.5)
def fresh():
    g.view_(['dir','dir2','a.txt','b.txt'], sets={'base':'/tmp/t27','dnd':'files','multi':'true','layout':'list'}); time.sleep(1.2)
fresh(); g.shot('/tmp/dn0.png')
# rows (list): find y of rows by screenshot guess: first row ~ y=86, pitch 38
rows=[86+38*i for i in range(4)]
drag(200,rows[2],200,rows[0])
e=g.ev(2)
check('drop of a file on a folder row', e!='TIMEOUT' and e['key']=='drop:move' and e['vals']==['/tmp/t27/dir','/tmp/t27/a.txt'], e)
fresh()
drag(200,rows[3],200,rows[1],ctrl=True)
e=g.ev(2)
check('Ctrl: copy', e!='TIMEOUT' and e['key']=='drop:copy' and e['vals'][:2]==['/tmp/t27/dir2','/tmp/t27/b.txt'], e)
fresh()
g.send(':: cmd=bind key=ctrl-a do=select-all'); g.key('ctrl+a'); time.sleep(0.3)
drag(200,rows[2],200,rows[1]) 
e=g.ev(2)
check('marked rows are dragged together', e!='TIMEOUT' and e['key']=='drop:move' and len(e['vals'])>=4, e)
fresh()
drag(200,rows[2],300,400)
e=g.ev(2)
check('drop on the empty list: target is empty (the folder shown)', e!='TIMEOUT' and e['key']=='drop:move' and e['vals'][0]=='' , e)
fresh()
drag(200,rows[0],200,rows[2])
e=g.ev(2)
check('a drop on a file row falls back to the folder shown', e!='TIMEOUT' and e['vals'][0]=='', e)
g.close()
print('ALL PASS' if all(res) else 'SOME FAIL')

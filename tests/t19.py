# phase 4.3/4.4: dialogs, toasts, empty placeholder
from gmdrv import *
X=lambda *a: subprocess.run(['xdotool']+list(a),env={**os.environ,'DISPLAY':':99'})
res=[]
def check(n,c,extra=''): res.append(c); print('PASS' if c else 'FAIL',n,extra)
g=GM(); time.sleep(1.5)
g.view_(['alpha','beta','gamma'], binds=[('ctrl-c','emit'),('f2','emit')]); time.sleep(1.0)
# a dialog while the view waits for the program
g.key('F2'); e=g.ev(2); check('f2 event', e!='TIMEOUT' and e['key']=='f2')
g.send(':: cmd=dialog id=ren title="Rename" text="New name for alpha.txt" input=true value="alpha.txt" select=stem ok="Rename"'); time.sleep(0.8)
g.shot('/tmp/d1.png')
g.typ('X'); g.key('Return'); e=g.ev(3)
check('prompt answer', e!='TIMEOUT' and e['key']=='dialog:ren:ok' and e['vals']==['X.txt'], e)
g.send(':: cmd=dialog id=del title="Delete 3 items?" text="They will be gone for good." ok="Delete" danger=true'); time.sleep(0.8)
g.shot('/tmp/d2.png')
g.key('Escape'); e=g.ev(3); check('confirm cancelled with Esc', e!='TIMEOUT' and e['key']=='dialog:del:cancel' and e['vals']==[], e)
g.send(':: cmd=dialog id=c title="alpha already exists" text="Replace it?" buttons="Replace|Keep both|Skip"'); time.sleep(0.6)
g.key('Return'); e=g.ev(3); check('first button is the default', e!='TIMEOUT' and e['key']=='dialog:c:b1', e)
g.send(':: cmd=dialog id=c2 title="Sure?" ok="Yes"'); time.sleep(0.6)
X('mousemove','100','100','click','1'); time.sleep(0.4)
X('key','space'); e=g.ev(2)
check('keyboard on the dialog works, a click behind it does not', e!='TIMEOUT' and e['key'].startswith('dialog:c2:'), e)
# toast with action
g.view_(['alpha','beta'], binds=[('ctrl-c','emit')]); time.sleep(0.8)
g.send(':: cmd=toast text="Moved 2 items to Trash" action="Undo" id=undo1 timeout=5000'); time.sleep(0.6)
g.shot('/tmp/d3.png')
X('mousemove','500','500'); time.sleep(0.2)
# find toast: click on the Undo button via screenshot coordinates later
# empty placeholder
g.view_([], sets={'empty':'Folder is empty','empty-icon':'folder-symbolic','empty-filtered':'No results'}); time.sleep(1.0)
g.shot('/tmp/d4.png')
g.view_(['alpha','beta'], sets={'empty-filtered':'Nothing matches'}); time.sleep(1.0); g.typ('zzz'); time.sleep(0.6)
g.shot('/tmp/d5.png')
print('ALL PASS' if all(res) else 'SOME FAIL'); g.close()

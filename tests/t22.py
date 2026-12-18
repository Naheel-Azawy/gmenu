# merged action bar: tools + path bar / search box in one row; path card
from gmdrv import *
X=lambda *a: subprocess.run(['xdotool']+list(a),env={**os.environ,'DISPLAY':':99'})
res=[]
def check(n,c,extra=''): res.append(c); print('PASS' if c else 'FAIL',n,extra)
g=GM(); time.sleep(1.5)
def setup(card=False):
    g.send(':: cmd=tool id=up icon=go-up-symbolic',
           ':: cmd=tool id=view icon=view-list-symbolic kind=menu menu=viewm side=end',
           ':: cmd=menu-item menu=viewm id=a label="A"')
    g.view_([f"item{i}" for i in range(10)], sets={'path':'/home/user/Documents/projects','path-home':'/home/user',
        **({'path-card':'true'} if card else {})}); time.sleep(1.2)
def click(x,y): X('mousemove',str(x),str(y),'click','1')
def crumb():
    click(105,37); return g.ev(1.5)
setup()
e=crumb(); check('path shown by default', e!='TIMEOUT' and e['key'].startswith('path:'), e)
setup(); g.typ('x'); time.sleep(0.6)
e=crumb(); check('typing hides the path bar', e=='TIMEOUT', e)
g.key('BackSpace'); time.sleep(0.6)
e=crumb(); check('empty search brings the path back', e!='TIMEOUT' and e['key'].startswith('path:'), e)
setup(); g.typ('x'); time.sleep(0.4); g.send(':: cmd=set query=""'); time.sleep(0.6)
setup(card=True)
click(600,37); e=g.ev(2); check('click beside crumbs asks for the card', e!='TIMEOUT' and e['key'].startswith('path-card:'), e)
setup(card=True); g.key('ctrl+l'); e=g.ev(2); check('ctrl-l asks for the card', e!='TIMEOUT' and e['key'].startswith('path-card:'), e)
setup(); click(600,37); time.sleep(0.5); g.typ('/x'); g.key('Return'); e=g.ev(2)
check('without path-card the inline entry still works', e!='TIMEOUT' and e['key']=='path-edit:/x', e)
g.close()
print('ALL PASS' if all(res) else 'SOME FAIL')

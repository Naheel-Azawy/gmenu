# phase 4.3: click on empty space clears the selection, long dialog text scrolls by keyboard
from gmdrv import *
from PIL import Image, ImageChops
X=lambda *a: subprocess.run(['xdotool']+list(a),env={**os.environ,'DISPLAY':':99'})
res=[]
def check(n,c,extra=''): res.append(c); print('PASS' if c else 'FAIL',n,extra)
g=GM(); time.sleep(1.5)
g.view_(['a','b','c'], sets={'multi':'true'}); time.sleep(1.2); g.send(':: cmd=bind key=ctrl-c do=emit', ':: cmd=bind key=ctrl-a do=select-all')
def fresh():
    g.view_(['a','b','c'], sets={'multi':'true'}); time.sleep(1.2); g.send(':: cmd=bind key=ctrl-c do=emit', ':: cmd=bind key=ctrl-a do=select-all')
fresh(); g.key('ctrl+a'); time.sleep(0.3); g.key('ctrl+c'); e=g.ev(2)
check('select all marks 3', e!='TIMEOUT' and len(e['vals'])==3, e)
fresh(); g.key('ctrl+a'); time.sleep(0.3)
X('mousemove','600','400','click','1'); time.sleep(0.5)
g.key('ctrl+c'); e=g.ev(2)
check('click on empty space clears the selection', e!='TIMEOUT' and len(e['vals'])==1, e)
fresh(); g.key('ctrl+a'); time.sleep(0.3)
X('mousemove','64','128','click','1'); time.sleep(0.5)
g.key('ctrl+c'); e=g.ev(2)
check('click on an item keeps selecting normally (one item)', e!='TIMEOUT' and len(e['vals'])==1, e)
# a view with other columns while a sort is set must not crash
g.view_(['b.txt','a.txt','c.txt'], sets={'columns':'Name:1;Size:@size','sort-default':'1','multi':'true'}); time.sleep(1.0)
g.view_(['x\\tb','y\\ta'], sets={'columns':'N:2:text;M:1:text','delim':'tab'}); time.sleep(1.0)
g.send(':: cmd=bind key=ctrl-c do=emit'); g.key('ctrl+c'); e=g.ev(2)
check('columns change with a sort set does not crash', e!='TIMEOUT', e)
g.send(':: cmd=dialog id=l title="Long" text="'+'\\n'.join('line %d'%i for i in range(80))+'" ok="Close"'); time.sleep(0.8)
g.shot('/tmp/d1.png'); g.key('Next'); g.key('Next'); time.sleep(0.5); g.shot('/tmp/d2.png')
d=ImageChops.difference(Image.open('/tmp/d1.png').convert('L'),Image.open('/tmp/d2.png').convert('L')).getbbox()
check('Page Down scrolls a long dialog text', d is not None)
g.close()
print('ALL PASS' if all(res) else 'SOME FAIL')

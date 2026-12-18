# phase 4.1: context menus
from gmdrv import *
X=lambda *a: subprocess.run(['xdotool']+list(a),env={**os.environ,'DISPLAY':':99'})
res=[]
def check(n,c,extra=''): res.append(c); print('PASS' if c else 'FAIL',n,extra)
g=GM(); time.sleep(1.5)
M=lambda *a: g.send(':: cmd=menu-item menu='+a[0]+' '+' '.join(a[1:]))
g.send(':: cmd=menu-item menu=ctx id=open label="Open" do=accept key=enter',
 ':: cmd=menu-item menu=ctx id=openwith label="Open With..." when=file,one',
 ':: cmd=menu-item menu=ctx id=extract label="Extract Here" when=file,one,ext:zip;tar',
 ':: cmd=menu-item menu=ctx sep=true',
 ':: cmd=menu-item menu=ctx id=copy label="Copy" key=ctrl-c',
 ':: cmd=menu-item menu=ctx id=rename label="Rename..." key=f2 when=one',
 ':: cmd=menu-item menu=ctx id=trash label="Move to Trash" key=del',
 ':: cmd=menu-item menu=ctx sep=true',
 ':: cmd=menu-item menu=ctx id=more label="More..." key=alt-x',
 ':: cmd=menu-item menu=ctx-empty id=newf label="New Folder..." key=ctrl-shift-n',
 ':: cmd=menu-item menu=ctx-empty id=all label="Select All" do=select-all key=ctrl-a')
g.view_(['dir','a.txt','b.zip','c.png'], sets={'multi':'true','base':'/tmp/gmt4','fileicons':'true'}); time.sleep(1.5)
def rclick(x,y): X('mousemove',str(x),str(y),'click','3'); time.sleep(0.7)
def rclick(x,y): X('mousemove',str(x),str(y),'click','3'); time.sleep(0.7)
def keys(*k):
    for x in k: X('key',x); time.sleep(0.25)
def fresh():
    g.view_(['dir','a.txt','b.zip','c.png'], sets={'multi':'true','base':'/tmp/gmt4','fileicons':'true'}); time.sleep(1.2)
fresh(); rclick(64,130); keys('Down','Return'); e=g.ev(3)
check('dir: Copy after Open', e!='TIMEOUT' and e['key']=='menu:copy' and e['vals']==['dir'], e)
fresh(); rclick(64,130); keys('Return'); e=g.ev(3)
check('Open is the accept action', e!='TIMEOUT' and e['ev']=='accept', e)
fresh(); rclick(192,130); keys('Down','Down','Return'); e=g.ev(3)
check('a.txt: no Extract entry', e!='TIMEOUT' and e['key']=='menu:copy' and e['vals']==['a.txt'], e)
fresh(); rclick(320,130); keys('Down','Down','Down','Return'); e=g.ev(3)
check('b.zip: Extract entry present', e!='TIMEOUT' and e['key']=='menu:copy' and e['vals']==['b.zip'], e)
g.send(':: cmd=bind key=ctrl-c do=emit')
fresh(); g.send(':: cmd=bind key=ctrl-c do=emit'); rclick(600,400); g.typ('select all'); time.sleep(0.3); X('key','Return'); time.sleep(0.6)
g.key('ctrl+c'); e=g.ev(3); check('empty space menu: Select All marks everything locally', e!='TIMEOUT' and e['key']=='ctrl-c' and len(e['vals'])==4, e)
fresh(); rclick(64,130); keys('Escape'); keys('Menu'); time.sleep(0.5); g.shot('/tmp/x3.png'); keys('Down','Down','Down','Return'); e=g.ev(3)
check('menu key opens it at the cursor', e!='TIMEOUT' and e['key']=='menu:trash', e)
g.close(); print('ALL PASS' if all(res) else 'SOME FAIL')

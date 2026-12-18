# phase 3: clicks on the chrome come back as events
from gmdrv import *
X=lambda *a: subprocess.run(['xdotool']+list(a),env={**os.environ,'DISPLAY':':99'})
res=[]
def check(n,c,extra=''): res.append(c); print('PASS' if c else 'FAIL',n,extra)
g=GM(); time.sleep(1.5)
def setup():
    g.send(':: cmd=tool id=back icon=go-previous-symbolic enabled=false',
     ':: cmd=tool id=fwd icon=go-next-symbolic',
     ':: cmd=tool id=up icon=go-up-symbolic',
     ':: cmd=tool id=view icon=view-list-symbolic kind=menu menu=viewm side=end',
     ':: cmd=tool id=hid icon=view-reveal-symbolic kind=toggle side=end',
     ':: cmd=menu-item menu=viewm id=sort-name label="Sort by name" checked=true',
     ':: cmd=menu-item menu=viewm id=sort-size label="Sort by size"',
     ':: cmd=side-begin end=__E__',
     "/home/user\tHome\tuser-home-symbolic\tPlaces\t","/home/user/Documents\tDocuments\tfolder-documents-symbolic\tPlaces\t",
     "/media/usb\tUSB stick\tdrive-removable-media-symbolic\tDevices\te","__E__")
    g.view_([f"item{i}" for i in range(10)], sets={'path':'/home/user/Documents/projects','path-home':'/home/user'}); time.sleep(1.2)
setup()
def click(x,y): X('mousemove',str(x),str(y),'click','1')
click(73,37); e=g.ev(2); check('fwd tool', e!='TIMEOUT' and e['key']=='tool:fwd', e)
setup(); click(40,37); e=g.ev(1.5); check('disabled back does nothing', e=='TIMEOUT')
setup(); click(108,37); e=g.ev(2); check('up tool', e!='TIMEOUT' and e['key']=='tool:up')
setup(); click(859,37); e=g.ev(2); check('toggle tool', e!='TIMEOUT' and e['key']=='tool:hid')
setup(); click(330,37); e=g.ev(2); check('crumb click', e!='TIMEOUT' and e['key']=='path:/home/user/Documents/projects', e)
setup(); click(82,138); e=g.ev(2); check('sidebar click', e!='TIMEOUT' and e['key']=='side:/home/user/Documents', e)
setup(); click(146,203); e=g.ev(2); check('eject', e!='TIMEOUT' and e['key']=='side-eject:/media/usb', e)
setup(); click(815,37); time.sleep(0.6); g.shot('/tmp/m1.png'); click(760,90); e=g.ev(2); check('menu item', e!='TIMEOUT' and e['key'].startswith('menu:'), e)
setup(); click(500,37); time.sleep(0.4); g.shot('/tmp/m2.png'); g.typ('/x'); g.key('Escape'); time.sleep(0.3)
click(180,300); g.view_(["a"]); 
g.close(); print('ALL PASS' if all(res) else 'SOME FAIL')

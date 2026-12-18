# phase 3.2-3.6: action bar, path bar, sidebar, status bar, state
from gmdrv import *
import json, shutil, urllib.parse
X=lambda *a: subprocess.run(['xdotool']+list(a),env={**os.environ,'DISPLAY':':99'})
shutil.rmtree('/tmp/st',ignore_errors=True)
env={'XDG_STATE_HOME':'/tmp/st'}
res=[]
def check(n,c): res.append(c); print('PASS' if c else 'FAIL',n)
g=GM('--state-key','t15',env=env); time.sleep(1.5)
g.send(':: cmd=tool id=back icon=go-previous-symbolic tooltip="Back" enabled=false',
 ':: cmd=tool id=fwd icon=go-next-symbolic tooltip="Forward"',
 ':: cmd=tool id=up icon=go-up-symbolic tooltip="Parent folder"',
 ':: cmd=tool id=view icon=view-list-symbolic kind=menu menu=viewm side=end tooltip="View"',
 ':: cmd=tool id=hid icon=view-reveal-symbolic kind=toggle side=end tooltip="Hidden files"',
 ':: cmd=menu-item menu=viewm id=sort-name label="Sort by name" checked=true',
 ':: cmd=menu-item menu=viewm id=sort-size label="Sort by size"',
 ':: cmd=menu-item menu=viewm sep=true',
 ':: cmd=menu-item menu=viewm id=zoom label="Zoom in"',
 ':: cmd=side-begin end=__E__',
 "/home/user\tHome\tuser-home-symbolic\tPlaces\t","/home/user/Documents\tDocuments\tfolder-documents-symbolic\tPlaces\t","/\tFilesystem\tdrive-harddisk-symbolic\tPlaces\t",
 "/media/usb\tUSB stick\tdrive-removable-media-symbolic\tDevices\te","__E__")
g.view_([f"item{i}" for i in range(30)], sets={'multi':'true','path':'/home/user/Documents/projects/gmenu','path-home':'/home/user','status':'%n items%?m{, %m selected}','status-right':'cursor: %c','side-active':'/home/user/Documents','preview':'echo hi {}'}); time.sleep(1.5)
g.shot('/tmp/c1.png')
# click tool
X('mousemove','50','50'); 
def click_text_at(x,y): X('mousemove',str(x),str(y),'click','1'); time.sleep(0.5)
g.key('ctrl+c') if False else None
# status updates on marks: press space? use ctrl-a via bind
g.send(':: cmd=bind key=ctrl-a do=select-all',':: cmd=bind key=ctrl-c do=emit'); time.sleep(0.3)
g.key('ctrl+a'); time.sleep(0.5); g.shot('/tmp/c2.png')
g.key('ctrl+l'); time.sleep(0.5); g.typ('/tmp/x y'); g.key('Return'); e=g.ev(3)
check('path edit event', e!='TIMEOUT' and e['key']=='path-edit:/tmp/x%20y')
g.view_([f"item{i}" for i in range(30)], sets={'path':'/home/user/Documents/projects/gmenu','path-home':'/home/user'}); time.sleep(1)
g.shot('/tmp/c3.png')
print(g.errs)
g.close()
f='/tmp/st/gmenu/t15.json'
print(open(f).read() if os.path.exists(f) else 'nostate')
print('ALL PASS' if all(res) else 'SOME FAIL')

# phase 4b: responsive panes, tool do= actions
from gmdrv import *
from PIL import Image
X=lambda *a: subprocess.run(['xdotool']+list(a),env={**os.environ,'DISPLAY':':99'})
res=[]
def check(n,c,extra=''): res.append(c); print('PASS' if c else 'FAIL',n,extra)
g=GM(); time.sleep(1.5)
g.send(':: cmd=tool id=sb icon=sidebar-show-symbolic kind=toggle do=toggle-sidebar active=true',
 ':: cmd=side-begin end=__E__',"/home/user\tHome\tuser-home-symbolic\tPlaces\t","__E__")
g.view_([f"item{i}" for i in range(10)], sets={'path':'/home/user'}); time.sleep(1.2)
def bright(box):
    g.shot('/tmp/t21.png'); im=Image.open('/tmp/t21.png').convert('L').crop(box)
    return sum(1 for p in im.getdata() if p>150)
n1=bright((0,95,120,145))
check('sidebar visible by default', n1>30, n1)
X('mousemove','40','37','click','1'); time.sleep(1.0)
n2=bright((0,95,120,145))
check('toggle tool hides sidebar', n2<n1/3, n2)
X('mousemove','40','37','click','1'); time.sleep(1.0)
n3=bright((0,95,120,145))
check('toggle tool shows sidebar', n3>30, n3)
g.close()
print('ALL PASS' if all(res) else 'SOME FAIL')

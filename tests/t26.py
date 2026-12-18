# phase 6.2: folder watching
from gmdrv import *
import shutil
res=[]
def check(n,c,extra=''): res.append(c); print('PASS' if c else 'FAIL',n,extra)
shutil.rmtree('/tmp/t26',ignore_errors=True); os.makedirs('/tmp/t26')
g=GM('--server'); time.sleep(1.5)
g.view_(['a','b','c']); time.sleep(1.0)
g.send(':: cmd=watch path="/tmp/t26"'); time.sleep(0.5)
open('/tmp/t26/new.txt','w').write('x'); time.sleep(1.2)
e=g.ev(2)
check('a new file sends the watch event', e!='TIMEOUT' and e['key']=='watch' and e['vals'][0]=='a', e)
for i in range(5): open('/tmp/t26/f%d'%i,'w').write('x'); time.sleep(0.05)
time.sleep(1.2); e=g.ev(2); e2=g.ev(1)
check('a burst of changes sends one event', e!='TIMEOUT' and e2=='TIMEOUT', (e,e2))
g.send(':: cmd=watch path=""'); time.sleep(0.4)
open('/tmp/t26/after.txt','w').write('x'); time.sleep(1.2); e=g.ev(1)
check('no event after the watch is cleared', e=='TIMEOUT', e)
g.close()
print('ALL PASS' if all(res) else 'SOME FAIL')

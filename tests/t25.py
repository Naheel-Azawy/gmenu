# phase 6.3: files on the clipboard
from gmdrv import *
res=[]
def check(n,c,extra=''): res.append(c); print('PASS' if c else 'FAIL',n,extra)
os.makedirs('/tmp/t25',exist_ok=True); open('/tmp/t25/a b.txt','w').write('x'); open('/tmp/t25/c.txt','w').write('x')
g=GM('--server'); time.sleep(1.5)
g.view_(['a','b'])
time.sleep(1.0)
g.send(':: cmd=clipboard-set mode=cut end=ZZ','/tmp/t25/a b.txt','/tmp/t25/c.txt','ZZ'); time.sleep(0.5)
g.send(':: cmd=clipboard-get id=p1'); e=g.ev(3)
check('clipboard round trip (cut, two paths)', e!='TIMEOUT' and e['key']=='clip:p1' and e['vals']==['cut','/tmp/t25/a b.txt','/tmp/t25/c.txt'], e)
g.send(':: cmd=clipboard-set mode=copy end=ZZ','/tmp/t25/c.txt','ZZ'); time.sleep(0.4)
g.send(':: cmd=clipboard-get id=p2'); e=g.ev(3)
check('copy mode', e!='TIMEOUT' and e['vals']==['copy','/tmp/t25/c.txt'], e)
g.send(':: cmd=clipboard-set mode=clear'); time.sleep(0.4)
g.send(':: cmd=clipboard-get id=p3'); e=g.ev(3)
check('clear', e!='TIMEOUT' and e['vals']==[''], e)
g.key('a'); time.sleep(0.2)   # window still takes keys
g.close()
print('ALL PASS' if all(res) else 'SOME FAIL')

from fz import *
import os,shutil
subprocess.run('/home/claude/t/xv.sh',shell=True)
os.environ['GMENU_OVERRIDE']='/home/claude/work4/build/gmenu'
shutil.rmtree('/tmp/j24',ignore_errors=True); os.makedirs('/tmp/j24/src'); os.makedirs('/tmp/j24/dst')
open('/tmp/j24/src/a.txt','w').write('A')
for n in 'bcde': open('/tmp/j24/dst/%s.txt'%n,'w').write(n)
shutil.rmtree('/tmp/fzcfg',ignore_errors=True); shutil.rmtree('/tmp/fzhome',ignore_errors=True); os.makedirs('/tmp/fzhome')
os.environ['PATH']='/tmp/slowbin:'+os.environ['PATH']
open('/tmp/slow.flag','w').close()
p=start('/tmp/j24/src'); time.sleep(1.5)
key('ctrl+t'); time.sleep(0.5)
key('ctrl+c'); key('ctrl+l'); time.sleep(0.8); typ('/tmp/j24/dst'); key('Return'); time.sleep(1.2)
key('Down','shift+Down','shift+Down'); time.sleep(0.4)       # marks c, d; cursor e
shot('r0','1000x900+0+0'); key('ctrl+v'); time.sleep(1.5); shot('r1','1000x900+0+0')
key('Up','shift+Up'); time.sleep(8); shot('r2','1000x900+0+0')
os.remove('/tmp/slow.flag')
print(os.listdir('/tmp/j24/dst'))
subprocess.run("pkill -f 'out/fmz' ; pkill -f build/gmenu",shell=True)

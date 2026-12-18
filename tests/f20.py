from fz import *
import os,shutil
subprocess.run('/home/claude/t/xv.sh',shell=True)
os.environ['GMENU_OVERRIDE']='/home/claude/work4/build/gmenu'
shutil.rmtree('/tmp/j20',ignore_errors=True); os.makedirs('/tmp/j20/src/dir'); os.makedirs('/tmp/j20/dst')
for n in ['a.txt','b.txt','c.txt']: open('/tmp/j20/src/'+n,'w').write('SRC-'+n)
open('/tmp/j20/src/dir/in.txt','w').write('in')
open('/tmp/j20/dst/a.txt','w').write('OLD-a')
os.system('cd /tmp/j20/src && zip -qr z.zip dir')
shutil.rmtree('/tmp/fzcfg',ignore_errors=True); shutil.rmtree('/tmp/fzhome',ignore_errors=True); os.makedirs('/tmp/fzhome')
R=lambda f: open(f).read() if os.path.exists(f) else None
ok=lambda n,c: print(('PASS ' if c else 'FAIL ')+n)
p=start('/tmp/j20/src'); time.sleep(1.5)
key('ctrl+t'); time.sleep(0.8); key('Down','shift+Down','shift+Down'); shot('k1','900x500+0+0')   # marks a.txt b.txt
key('ctrl+c'); time.sleep(0.5)
key('ctrl+l'); time.sleep(0.8); typ('/tmp/j20/dst'); key('Return'); time.sleep(1.2)
key('ctrl+v'); time.sleep(1.2); shot('k2','900x500+0+0')   # conflict dialog
key('Tab'); time.sleep(0.3); shot('k2b','900x500+0+0')
key('Escape'); time.sleep(0.8)
ok('cancel dialog: nothing copied', sorted(os.listdir('/tmp/j20/dst'))==['a.txt'] and R('/tmp/j20/dst/a.txt')=='OLD-a')
key('ctrl+v'); time.sleep(1.0)
key('Right','Return'); time.sleep(2.5); shot('k3','900x500+0+0')   # Replace
ok('replace', R('/tmp/j20/dst/a.txt')=='SRC-a.txt' and R('/tmp/j20/dst/b.txt')=='SRC-b.txt')
key('ctrl+v'); time.sleep(1.0); key('Return'); time.sleep(2.5)       # Keep both
print('dst',sorted(os.listdir('/tmp/j20/dst')))
ok('keep both', R('/tmp/j20/dst/a (2).txt')=='SRC-a.txt' and R('/tmp/j20/dst/b (2).txt')=='SRC-b.txt')
open('/tmp/j20/dst/a.txt','w').write('KEEP')
key('ctrl+v'); time.sleep(1.0); key('Right','Right','Return'); time.sleep(2.5)   # Skip
ok('skip', R('/tmp/j20/dst/a.txt')=='KEEP')
shot('k4','900x500+0+0')
print('LOG',log()[-200:])
subprocess.run("pkill -f 'out/fmz' ; pkill -f build/gmenu",shell=True)

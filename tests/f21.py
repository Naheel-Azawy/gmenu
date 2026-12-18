from fz import *
import os,shutil
subprocess.run('/home/claude/t/xv.sh',shell=True)
os.environ['GMENU_OVERRIDE']='/home/claude/work4/build/gmenu'
shutil.rmtree('/tmp/j21',ignore_errors=True); os.makedirs('/tmp/j21/src/dir'); os.makedirs('/tmp/j21/dst')
for n in ['a.txt','b.txt','c.txt']: open('/tmp/j21/src/'+n,'w').write('SRC-'+n)
open('/tmp/j21/src/dir/in.txt','w').write('in')
os.system('cd /tmp/j21/src && zip -qr z.zip dir && rm -rf dir')
shutil.rmtree('/tmp/fzcfg',ignore_errors=True); shutil.rmtree('/tmp/fzhome',ignore_errors=True); os.makedirs('/tmp/fzhome')
R=lambda f: open(f).read() if os.path.exists(f) else None
ok=lambda n,c: print(('PASS ' if c else 'FAIL ')+n)
X=lambda *a: subprocess.run(['xdotool']+list(a),env=ENV)
def click(x,y,b='1'): X('mousemove',str(x),str(y)); time.sleep(0.3); X('click',b); time.sleep(0.9)
os.environ['PATH']='/tmp/slowbin:'+os.environ['PATH']
p=start('/tmp/j21/src'); time.sleep(1.5)
key('ctrl+t'); time.sleep(0.8)
# --- slow copy with progress, cancel
key('shift+Down','shift+Down'); key('ctrl+c'); time.sleep(0.4)
key('ctrl+l'); time.sleep(0.8); typ('/tmp/j21/dst'); key('Return'); time.sleep(1.2)
open('/tmp/slow.flag','w').close(); key('ctrl+v'); time.sleep(2.2); shot('m1','1000x1080+0+0')
# cancel button of the job row: find via screenshot later; use gmenu key? click bottom area
open('/tmp/slow.flag','w').close()
open('/tmp/m1.txt','w').write(str(os.listdir('/tmp/j21/dst')))
click(812,806); time.sleep(1.5); shot('m2','1000x900+0+0')
ok('cancel leaves nothing', os.listdir('/tmp/j21/dst')==[] and R('/tmp/j21/src/a.txt')=='SRC-a.txt')
os.remove('/tmp/slow.flag')
# --- copy completes, refresh keeps cursor and marks
key('ctrl+v'); time.sleep(1.0); shot('m3','1000x300+0+0'); time.sleep(1.0); shot('m3a','1000x300+0+0'); time.sleep(1.0); shot('m3c','1000x300+0+0')
time.sleep(2); shot('m3b','1000x400+0+0')
ok('copy done', sorted(os.listdir('/tmp/j21/dst'))==['a.txt','b.txt'])
# --- trash dst files (Delete key, first choice trash), undo
key('shift+Down'); key('Delete'); time.sleep(0.8); shot('m4','1000x900+0+0')
key('Return'); time.sleep(2.0); shot('m5','1000x900+0+0')
ok('trashed', sorted(os.listdir('/tmp/j21/dst'))==['b.txt'])
click(495,800); time.sleep(2.0); shot('m6','1000x900+0+0')
ok('undo restored', sorted(os.listdir('/tmp/j21/dst'))==['a.txt','b.txt'] and R('/tmp/j21/dst/a.txt')=='SRC-a.txt')
# permanent delete of the cursor item
key('Delete'); time.sleep(0.8); key('Right','Return'); time.sleep(2.0); shot('m7','1000x900+0+0')
print('after delete', sorted(os.listdir('/tmp/j21/dst')))
# move: back to src, cut z.zip and c.txt, paste in dst
key('alt+Left'); time.sleep(1.2)
key('End'); key('shift+Up'); key('ctrl+x'); time.sleep(0.4)
key('alt+Right'); time.sleep(1.2); key('ctrl+v'); time.sleep(2.5); shot('m8','1000x900+0+0')
print('dst', sorted(os.listdir('/tmp/j21/dst')), 'src', sorted(os.listdir('/tmp/j21/src')))
key('End'); time.sleep(0.4)
click(400,118,'3'); time.sleep(0.8); shot('m9','1000x900+0+0'); typ('Extract'); time.sleep(0.5); key('Return'); time.sleep(3); shot('m10','1000x900+0+0')
print('dst', sorted(os.listdir('/tmp/j21/dst')))
ok('extract', R('/tmp/j21/dst/z.zip-extracted/dir/in.txt')=='in')
# compress b.txt
click(400,80,'3'); time.sleep(0.8); typ('Compress'); key('Return'); time.sleep(1.0); shot('m11','1000x900+0+0')
key('Return'); time.sleep(1.0); shot('m12','1000x900+0+0')
typ('pack'); key('Return'); time.sleep(3); shot('m13','1000x900+0+0')
print('dst', sorted(os.listdir('/tmp/j21/dst')))
subprocess.run("pkill -f 'out/fmz' ; pkill -f build/gmenu",shell=True)

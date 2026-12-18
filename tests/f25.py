from fz import *
import os,shutil
subprocess.run('/home/claude/t/xv.sh',shell=True)
os.environ['GMENU_OVERRIDE']='/home/claude/work4/build/gmenu'
shutil.rmtree('/tmp/ls1',ignore_errors=True); os.makedirs('/tmp/ls1/zdir'); os.makedirs('/tmp/ls1/adir')
os.chdir('/tmp/ls1')
for n in ['b.txt','Afile']: open(n,'w').write('x')
os.symlink('zdir','alink'); os.symlink('b.txt','blink'); os.symlink('nowhere','broken')
shutil.rmtree('/tmp/fzcfg',ignore_errors=True); shutil.rmtree('/tmp/fzhome',ignore_errors=True); os.makedirs('/tmp/fzhome')
p=start('/tmp/ls1'); time.sleep(1.5)
key('ctrl+t'); key('ctrl+t'); time.sleep(0.8); shot('s1','900x330+0+0')
X=lambda *a: subprocess.run(['xdotool']+list(a),env=ENV)
X('mousemove','570','73'); time.sleep(0.3); X('click','1'); time.sleep(1); shot('s2','900x330+0+0')   # sort by size
X('mousemove','570','73'); time.sleep(0.3); X('click','1'); time.sleep(1); shot('s3','900x330+0+0')   # desc
subprocess.run("pkill -f 'out/fmz' ; pkill -f build/gmenu",shell=True)

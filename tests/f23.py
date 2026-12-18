from fz import *
import os,shutil
subprocess.run('/home/claude/t/xv.sh',shell=True)
os.environ['GMENU_OVERRIDE']='/home/claude/work4/build/gmenu'
shutil.rmtree('/tmp/j23',ignore_errors=True); os.makedirs('/tmp/j23/src'); os.makedirs('/tmp/j23/dst')
open('/tmp/j23/src/a.txt','w').write('A')
shutil.rmtree('/tmp/fzcfg',ignore_errors=True); shutil.rmtree('/tmp/fzhome',ignore_errors=True); os.makedirs('/tmp/fzhome')
ok=lambda n,c: print(('PASS ' if c else 'FAIL ')+n)
os.environ['PATH']='/tmp/slowbin:'+os.environ['PATH']
open('/tmp/slow.flag','w').close()
p=start('/tmp/j23/src'); time.sleep(1.5)
key('ctrl+t'); time.sleep(0.5); key('ctrl+t'); time.sleep(0.5); key('ctrl+t'); time.sleep(0.5)
key('Down','ctrl+c'); key('ctrl+l'); time.sleep(0.8); typ('/tmp/j23/dst'); key('Return'); time.sleep(1.2)
key('ctrl+v'); time.sleep(1.5)
key('ctrl+q'); time.sleep(1.0); shot('q1','1000x900+0+0')
alive=subprocess.run("pgrep -f 'build/gmenu'",shell=True,capture_output=True).stdout.strip()!=b''
ok('window still open on quit with job',alive)
key('Return'); time.sleep(2.0); shot('q2','1000x900+0+0'); print(subprocess.run('ps aux | grep -E "[o]ut/fmz|[b]uild/gmenu" | cut -c1-150',shell=True,capture_output=True,text=True).stdout)
alive=subprocess.run("pgrep -f 'build/gmenu'",shell=True,capture_output=True).stdout.strip()!=b''
ok('closed after confirm',not alive)
time.sleep(1); print('dst',os.listdir('/tmp/j23/dst'))
os.remove('/tmp/slow.flag')
subprocess.run("pkill -f 'out/fmz' ; pkill -f build/gmenu",shell=True)

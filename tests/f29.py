from fz import *
import os,shutil
subprocess.run('/home/claude/t/xv.sh',shell=True)
os.environ['GMENU_OVERRIDE']='/home/claude/work4/build/gmenu'
shutil.rmtree('/tmp/fzcfg',ignore_errors=True); shutil.rmtree('/tmp/fzhome',ignore_errors=True); os.makedirs('/tmp/fzhome')
p=start('/tmp/th'); time.sleep(6); shot('th1','900x400+0+0')
print(os.listdir('/tmp/fzhome/.cache/thumbnails/large') if os.path.isdir('/tmp/fzhome/.cache/thumbnails/large') else 'none')
subprocess.run("pkill -f 'out/fmz' ; pkill -f build/gmenu",shell=True)

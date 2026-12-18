from fz import *
import os,shutil
subprocess.run('/home/claude/t/xv.sh',shell=True)
os.environ['GMENU_OVERRIDE']='/home/claude/work4/build/gmenu'
shutil.rmtree('/tmp/j30',ignore_errors=True); os.makedirs('/tmp/j30')
open('/tmp/j30/a.txt','w').write('x')
shutil.rmtree('/tmp/fzcfg',ignore_errors=True); shutil.rmtree('/tmp/fzhome',ignore_errors=True)
os.makedirs('/tmp/fzhome/.local/share/applications'); os.makedirs('/tmp/fzcfg')
open('/tmp/fzhome/.local/share/applications/mytest.desktop','w').write("[Desktop Entry]\nType=Application\nName=My Test Viewer\nExec=sh -c 'echo \"$0\" > /tmp/ow.out' %f\nMimeType=text/plain;\n")
open('/tmp/fzcfg/mimeapps.list','w').write("[Added Associations]\ntext/plain=mytest.desktop;\n")
if os.path.exists('/tmp/ow.out'): os.remove('/tmp/ow.out')
ok=lambda n,c: print(('PASS ' if c else 'FAIL ')+n)
X=lambda *a: subprocess.run(['xdotool']+list(a),env=ENV)
p=start('/tmp/j30'); time.sleep(1.5)
key('ctrl+t'); time.sleep(0.6)
X('mousemove','400','80'); time.sleep(0.3); X('click','3'); time.sleep(0.9); typ('Open with'); time.sleep(0.4); key('Return'); time.sleep(1.5); shot('ow1','900x500+0+0')
typ('My Test'); time.sleep(0.4); key('Return'); time.sleep(2.0)
ok('Open with runs the chosen application', open('/tmp/ow.out').read().strip()=='/tmp/j30/a.txt' if os.path.exists('/tmp/ow.out') else False)
subprocess.run("pkill -f 'out/fmz' ; pkill -f build/gmenu",shell=True)

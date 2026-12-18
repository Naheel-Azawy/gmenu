from fz import *
import os,shutil
subprocess.run('/home/claude/t/xv.sh',shell=True)
os.environ['GMENU_OVERRIDE']='/home/claude/work4/build/gmenu'
shutil.rmtree('/tmp/j28',ignore_errors=True); os.makedirs('/tmp/j28/dir'); os.makedirs('/tmp/j28/other')
for n in ['a.txt','b.txt','c.txt']: open('/tmp/j28/'+n,'w').write('x')
shutil.rmtree('/tmp/fzcfg',ignore_errors=True); shutil.rmtree('/tmp/fzhome',ignore_errors=True); os.makedirs('/tmp/fzhome')
ok=lambda n,c: print(('PASS ' if c else 'FAIL ')+n)
X=lambda *a: subprocess.run(['xdotool']+list(a),env=ENV)
def drag(x1,y1,x2,y2,ctrl=False):
    x1=min(x1,235)  # on the name
    X('mousemove',str(x1),str(y1)); time.sleep(0.3); X('mousedown','1'); time.sleep(0.2)
    for i in range(1,11):
        X('mousemove',str(x1+(x2-x1)*i//10),str(y1+(y2-y1)*i//10)); time.sleep(0.08)
    if ctrl: X('keydown','ctrl'); time.sleep(0.2)
    X('mousemove',str(x2+1),str(y2+1)); time.sleep(0.4); X('mouseup','1')
    if ctrl: X('keyup','ctrl')
    time.sleep(2.0)
p=start('/tmp/j28'); time.sleep(1.5)
key('ctrl+t'); time.sleep(1.5); shot('d1','900x400+0+0')
# rows: dir, other, a.txt, b.txt, c.txt at y=80+38*i
drag(300,80+38*2,300,80+38*0)          # a.txt -> dir (move)
ok('move into folder', os.path.exists('/tmp/j28/dir/a.txt') and not os.path.exists('/tmp/j28/a.txt'))
drag(300,80+38*3-38,300,80+38*1,ctrl=True)   # b.txt (now row 2) -> other with ctrl: copy
ok('Ctrl: copy into folder', os.path.exists('/tmp/j28/other/b.txt') and os.path.exists('/tmp/j28/b.txt'))
# to the sidebar Trash entry
shot('d2','900x400+0+0')
drag(300,80+38*2,63,138)               # next file -> Trash
ok('drop on the sidebar Trash entry', os.path.isdir('/tmp/fzhome/.local/share/Trash/files') and os.listdir('/tmp/fzhome/.local/share/Trash/files')==['b.txt'] and not os.path.exists('/tmp/j28/b.txt'))
shot('d3','900x400+0+0')
subprocess.run("pkill -f 'out/fmz' ; pkill -f build/gmenu",shell=True)

from fz import *
import os,shutil
subprocess.run('/home/claude/t/xv.sh',shell=True)
os.environ['GMENU_OVERRIDE']='/home/claude/work4/build/gmenu'
X=lambda *a: subprocess.run(['xdotool']+list(a),env=ENV)
def click(x,y,b='1'): X('mousemove',str(x),str(y)); time.sleep(0.3); X('click',b); time.sleep(0.9)
shutil.rmtree('/tmp/f6',ignore_errors=True); os.makedirs('/tmp/f6/sub/inner'); os.makedirs('/tmp/f6/empty')
for n in ['alpha.txt','beta.zip','gamma.png']: open('/tmp/f6/'+n,'w').write('x')
shutil.rmtree('/tmp/fzcfg',ignore_errors=True); shutil.rmtree('/tmp/fzhome',ignore_errors=True); os.makedirs('/tmp/fzhome')
p=start('/tmp/f6'); time.sleep(1.5)
key('Right'); time.sleep(0.8); shot('h1','900x500+0+0')     # grid: stays in folder, cursor moves
click(368,164,'3'); shot('h2','900x700+0+0')                  # full context menu
key('Escape'); time.sleep(0.6)
key('ctrl+n'); time.sleep(1); shot('h3','900x500+0+0')        # small popup
key('Return'); time.sleep(0.8); shot('h4','900x500+0+0')
typ('newdir'); key('Return'); time.sleep(1.5); shot('h5','900x400+0+0')
print(os.path.isdir('/tmp/f6/newdir'))
key('alt+Left'); time.sleep(1.2)
typ('alpha'); key('Delete'); time.sleep(1); shot('h6','900x700+0+0')
click(392,461); time.sleep(1.5); shot('h7','900x500+0+0'); print('alpha gone',not os.path.exists('/tmp/f6/alpha.txt'))
click(63,140); time.sleep(1.5); shot('h8','900x500+0+0')
key('Return'); time.sleep(1); shot('h8b','900x500+0+0'); key('Escape'); time.sleep(0.8)
key('ctrl+3'); time.sleep(1); shot('h9','900x400+0+0')
click(300,106,"3"); shot('h10','900x400+0+0')
click(330,181); time.sleep(1.5); shot('h11','900x500+0+0'); print('restored',os.path.exists('/tmp/f6/alpha.txt'))
click(45,153); time.sleep(1.5); shot('h12','900x300+0+0')
print('LOG',log()[-300:])
subprocess.run("pkill -f 'out/fmz' ; pkill -f build/gmenu",shell=True)

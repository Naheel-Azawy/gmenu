# stpv in the preview pane: an image and a text file (stpv from /home/claude/work_stpv)
from fz import *
import os, shutil
os.environ['GMENU_OVERRIDE'] = '/home/claude/work4/build/gmenu'
shutil.rmtree('/tmp/j31', ignore_errors=True); os.makedirs('/tmp/j31')
from PIL import Image
Image.new('RGB', (400, 300), (255, 0, 0)).save('/tmp/j31/a.png')
open('/tmp/j31/b.txt', 'w').write('hello preview\n')
shutil.rmtree('/tmp/j31bin', ignore_errors=True); os.makedirs('/tmp/j31bin')
os.symlink('/home/claude/work_stpv/stpv', '/tmp/j31bin/stpv')
os.environ['PATH'] = '/tmp/j31bin:' + os.environ['PATH']
os.environ['XDG_CACHE_HOME'] = '/tmp/j31cache'
p = start('/tmp/j31'); time.sleep(2.0)
key('F3'); time.sleep(2.5)
shot('pv31', '1000x650+0+0')
from PIL import Image as I
px = I.open('/tmp/pv31.png').convert('RGB').getpixel((700, 180))
print(('PASS' if px[0] > 200 and px[1] < 40 else 'FAIL'), 'stpv image shown in the preview pane', px)
subprocess.run("pkill -f 'out/fmz' ; pkill -f build/gmenu", shell=True)

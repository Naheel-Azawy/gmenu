# Down in the grid moves by the number of columns the window has now
from gmdrv import *
import subprocess
g = GM('--layout', 'grid')
time.sleep(1.2)
items = ["item%02d" % i for i in range(40)]

def down_from_first(width):
    g.view_(items, sets={'base': '/tmp/gmt'})
    time.sleep(1)
    wid = subprocess.run("xdotool search --class gmenu | head -1", shell=True,
                         capture_output=True, text=True).stdout.strip()
    subprocess.run(f"xdotool windowsize {wid} {width} 600", shell=True)
    time.sleep(1.0)
    g.key('Home'); time.sleep(0.3); g.key('Down'); time.sleep(0.3); g.key('Return')
    return int(g.ev()['vals'][0][4:])   # index of the item one row down = columns

wide, narrow, wide2 = down_from_first(1000), down_from_first(450), down_from_first(1000)
print("columns wide/narrow/wide again:", wide, narrow, wide2)
print("PASS" if narrow < wide and wide == wide2 else "FAIL", "columns follow the window width")
g.close()
print("ALL PASS" if narrow < wide and wide == wide2 else "FAILED")

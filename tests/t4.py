from gmdrv import *
g=GM('--layout','list')
time.sleep(1.2)
items=["..","\x1b[01;34msub\x1b[0m","a.txt","b.png","c.py","d.py","e.py"]
g.view_(items, sets={'base':'/tmp/gmt','fileicons':'true','multi':'true',
   'preview':"[ -e {} ] && (if [ -d {} ]; then ls -la {}; else head -c 300 {}; fi)",'header':'\x1b[1;32m/tmp/gmt\x1b[0m'},
   binds=[('shift-down','toggle+down'),('shift-up','toggle+up'),('ctrl-a','select-all'),('ctrl-g','clear-selection'),('ctrl-c','emit'),('ctrl-t','toggle-layout')])
time.sleep(1.5)
g.key('Down','shift+Down','shift+Down','Down')   # cursor sub; marks sub,a.txt; cursor b.png->c.py
time.sleep(0.8); g.shot('/tmp/t4_a.png')
g.key('ctrl+c'); print("ctrl-c with marks:", g.ev())
g.view_(items, sets={'base':'/tmp/gmt','fileicons':'true','multi':'true','index':'3'}, binds=[('ctrl-a','select-all'),('ctrl-t','toggle-layout')])
time.sleep(1); g.key('ctrl+a'); g.key('Return'); print("select-all+enter:", g.ev())
g.view_(items, sets={'base':'/tmp/gmt','fileicons':'true','index':'4'})
time.sleep(1); g.shot('/tmp/t4_b.png'); g.typ('py'); g.key('Return'); print("index4 then typed py:", g.ev())
g.view_(items, sets={'base':'/tmp/gmt','fileicons':'true','index':'4'}, binds=[('ctrl-t','toggle-layout')])
time.sleep(1); g.key('ctrl+t'); time.sleep(1.2); g.shot('/tmp/t4_c.png'); g.key('Return'); print("after toggle:", g.ev())
print("stderr:", g.errs); g.close()

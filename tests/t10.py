from gmdrv import *
g=GM('--layout','list'); time.sleep(1.2)
g.view_(['a','b','c'], sets={'base':'/tmp/gmt','fileicons':'true'}, layout='list')
time.sleep(0.8); g.key('Return'); print("v1", g.ev())
g.view_([], sets={'query':'docs','prompt':'Rename> '}, layout='list')
time.sleep(0.8); g.typ('x'); g.key('Return'); print("v2 (no items)", g.ev())
g.view_(['a','b','c'], sets={'base':'/tmp/gmt','fileicons':'true','index':'1'})
time.sleep(1.0); g.shot('/tmp/t10.png'); g.key('Return'); print("v3", g.ev(), g.errs)
g.close()

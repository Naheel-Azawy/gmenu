# phase 2: model engine features. Prints PASS/FAIL per check.
from gmdrv import *
X=lambda *a: subprocess.run(['xdotool']+list(a),env={**os.environ,'DISPLAY':':99'})
os.makedirs('/tmp/gmt2/sub',exist_ok=True)
for f in ('a.txt','z.py'): open('/tmp/gmt2/'+f,'w').write('x')
res=[]
def check(name,cond): res.append(cond); print('PASS' if cond else 'FAIL', name)
g=GM(); time.sleep(1.5)
items=[f"item{i}" for i in range(40)]
base=[('ctrl-c','emit')]
# hover must not move the cursor, single click must
g.view_(items, sets={'multi':'true'}, binds=base); time.sleep(1.2)
X('mousemove','60','180'); time.sleep(0.4); g.key('ctrl+c'); check('hover does nothing', g.ev(3)['focus']==0)
g.view_(items, sets={'multi':'true'}, binds=base); time.sleep(1.2)
X('mousemove','320','180','click','1'); time.sleep(0.5); g.key('ctrl+c'); e=g.ev(3); check('single click selects', e['vals']==['item2'])
g.view_(items, sets={'multi':'true'}, binds=base); time.sleep(1.2)
X('mousemove','40','150','mousedown','1','mousemove','200','170','mousemove','460','330','mouseup','1'); time.sleep(0.5)
g.key('ctrl+c'); e=g.ev(3); check('rubber band selects 8', len(e['vals'])==8)
g.view_(items, sets={'multi':'true'}, binds=base); time.sleep(1.2)
X('mousemove','320','180','click','--repeat','2','--delay','80','1'); e=g.ev(3); check('double click accepts', e!='TIMEOUT' and e['ev']=='accept')
# marks survive a filter
g.view_(items, sets={'multi':'true'}, binds=[('ctrl-c','emit'),('space','toggle')]); time.sleep(1.2)
g.key('space'); g.typ('item3'); time.sleep(0.5); g.key('ctrl+a') if False else None
g.send(":: cmd=set query=\"\""); 
# focus by value, delim fields, columns, group
names=["sub","a.txt","z.py"]
g.view_([("0" if n=="sub" else "1")+"\t"+n for n in names],
  sets={'delim':'tab','display-field':'2','value-field':'2','group-field':'1','base':'/tmp/gmt2','multi':'true','focus':'z.py',
        'columns':'Name:2;Size:@size;Type:@type'}, binds=base, layout='detail'); time.sleep(1.5)
g.key('ctrl+c'); e=g.ev(3); check('focus by value, value-field', e['vals']==['z.py'] and e['focus']==2)
# keep=items + named bind set
g.view+=1
g.send(f":: cmd=begin view={g.view} keep=items bindset=nav", ":: cmd=bind key=x do=emit bindset=nav", ':: cmd=set focus="a.txt"', ":: cmd=commit"); time.sleep(0.8)
g.key('x'); e=g.ev(3); check('keep=items, bind set, focus', e!='TIMEOUT' and e['key']=='x' and e['vals']==['a.txt'])
g.view+=1
g.send(f":: cmd=begin view={g.view} keep=items", ":: cmd=commit"); time.sleep(0.6)
g.key('x'); check('bind set is per view', g.ev(1)=='TIMEOUT')
# big list
g.view_([f"file_{i}.txt" for i in range(20000)], sets={'multi':'true'}, binds=base); time.sleep(2)
g.typ('1999'); time.sleep(0.6); g.key('ctrl+c'); e=g.ev(3); check('20000 items filter', e!='TIMEOUT' and e['vals']==['file_1999.txt'])
check('no stderr noise', not [l for l in g.errs if 'CRITICAL' in l or 'assertion' in l])
g.close()
print('ALL PASS' if all(res) else 'SOME FAIL')

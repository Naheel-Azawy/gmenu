# Files view: a drag beside the items draws the selection rectangle, a drag from an icon does not
import subprocess, os
import shutil; shutil.rmtree('/tmp/t31d', ignore_errors=True); os.makedirs('/tmp/t31d')
for i in range(1, 9): open(f'/tmp/t31d/f{i}.txt', 'w').write('x')
def run(lay, *xy):
    env = dict(os.environ, DISPLAY=':99', LAY=lay)
    out = subprocess.run(['sh', '/home/claude/work4/tests/t31.sh', *map(str, xy)], env=env,
                         capture_output=True, text=True, timeout=40).stdout
    return out.strip().replace('marked: ', '').split()
ok_all = True
def check(name, cond, got):
    global ok_all; ok_all &= cond
    print(('PASS ' if cond else 'FAIL ') + name, got)
a = run('grid', 20, 180, 200, 250, 350, 300)
check('grid: rectangle from beside an item', a == ['f1.txt', 'f2.txt', 'f3.txt', 'f8.txt'], a)
a = run('grid', 64, 110, 200, 250, 350, 300)
check('grid: no rectangle from an icon', a == ['f1.txt'], a)
a = run('list', 600, 80, 600, 120, 600, 160)
check('list: rectangle from right of the names', a == ['f1.txt', 'f2.txt', 'f3.txt'], a)
print('ALL PASS' if ok_all else 'FAILED')

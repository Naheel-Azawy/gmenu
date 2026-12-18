# A narrow window: F9 shows the sidebar over the list, choosing an entry sends it and closes the sidebar
import subprocess, os
from PIL import Image
os.makedirs('/tmp/rb', exist_ok=True)
out = subprocess.run(['sh', '/home/claude/work4/tests/t32.sh'], env=dict(os.environ, DISPLAY=':99'),
                     capture_output=True, text=True, timeout=40).stdout
px = lambda f: Image.open(f).convert('RGB').getpixel((100, 300))
ok = [
    ('hidden at first', px('/tmp/so0.png')[0] < 8),
    ('F9 shows it over the list', 10 <= px('/tmp/so1.png')[0] <= 30),
    ('an entry sends its event', 'event: key side:/home' in out),
    ('and closes the sidebar', px('/tmp/so2.png')[0] < 8),
]
for n, c in ok: print(('PASS ' if c else 'FAIL ') + n)
print('ALL PASS' if all(c for _, c in ok) else 'FAILED')

import subprocess, time, os
ENV={**os.environ,'DISPLAY':':99'}
def start(d='/tmp/fz'):
    subprocess.run("pkill -f 'out/fmz' ; pkill -f build/gmenu; sleep 0.3", shell=True)
    p=subprocess.Popen(['/tmp/fzrun.sh',d]); time.sleep(2.5); return p
def key(*k):
    for x in k:
        subprocess.run(['xdotool','key','--delay','40',x],env=ENV); time.sleep(0.25)
def typ(t): subprocess.run(['xdotool','type','--delay','40',t],env=ENV); time.sleep(0.4)
def shot(name,crop='960x660+480+200'):
    subprocess.run(['import','-window','root',f'/tmp/{name}.png'],env=ENV)
    subprocess.run(['convert',f'/tmp/{name}.png','-crop',crop,'+repage',f'/tmp/{name}_c.png'])
def log(): return open('/tmp/fz.log').read()

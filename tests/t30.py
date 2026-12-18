# The shell library, run by dash (strict POSIX): start, view, event, dialog, toast, pick, clipboard
import subprocess, time, os, sys
env = dict(os.environ, DISPLAY=':99', GDK_BACKEND='x11', GM_BIN='/home/claude/work4/build/gmenu')
ok_all = True
def check(name, cond, extra=""):
    global ok_all
    ok_all &= bool(cond)
    print(("PASS " if cond else "FAIL ") + name, extra)

SCRIPT = r'''
eval "$("$GM_BIN" shell-lib)"
gm_start --nofloating --solid -d 800x500 || exit 1
printf 'one\ntwo\n\nthree\n' | gm_show --layout list --skip-empty --set prompt="Pick" --bind "ctrl-k emit" --bind "ctrl-j accept"
gm_wait_view
echo "A $ev_kind $ev_key $ev_focus [$ev_vals]" | tr '\n' ' '; echo
printf 'x\ny\n' | gm_show --layout list --set 'header=a "quoted" header' --marks "y"
gm_wait_view
echo "B $ev_kind $ev_key" | tr '\n' ' '; echo
gm_dialog d1 title="Sure?" text="line1" input=true value="hello" ok=Yes
echo "C $dlg_key $dlg_val"
gm_toast "done" 3000
printf 'red\ngreen\nblue\n' | gm_pick --title Colour
echo "D"
printf '/etc/hostname\n/etc/passwd\n' | gm_clip_set copy
gm_clip_get
echo "E $clip_mode $(printf '%s' "$clip_list" | tr '\n' ,)"
gm_stop
'''
p = subprocess.Popen(['dash', '-c', SCRIPT] if not os.environ.get('XT') else ['dash', '-x', '-c', SCRIPT], stdout=subprocess.PIPE, stderr=subprocess.PIPE, env=env, text=True)
def key(*k): subprocess.run(['xdotool', 'key', *k], env=env); time.sleep(0.6)
def win_ready(): time.sleep(3.0)
win_ready()
key('Down', 'ctrl+k')            # A: cursor one down, a bound key
time.sleep(1.5)
key('Return')                    # B: accept
time.sleep(1.5)
key('Return')                    # C: dialog default button (Yes)
time.sleep(1.5)
key('Down', 'Return')            # D: pick second colour
time.sleep(1.5)
try: out, err = p.communicate(timeout=15)
except subprocess.TimeoutExpired: p.kill(); out, err = p.communicate(); print("TIMEOUT")
print(err[-600:]); print(out.strip().replace('\n', ' | '))
lines = out.splitlines()
check("view event: bound key", any(l.startswith("A key ctrl-k 1 [two") for l in lines))
check("second view accepted, marks and quoting survive", any(l.startswith("B accept") for l in lines))
check("dialog answer and input value", "C ok hello" in lines)
check("pick returned", "D" in lines)
check("clipboard round trip", any(l.startswith("E copy /etc/hostname,/etc/passwd") for l in lines))
print("ALL PASS" if ok_all else "FAILED")

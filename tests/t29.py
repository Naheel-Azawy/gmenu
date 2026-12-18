# Classic mode (plain dmenu): a click on an item launches it
import subprocess, time, os
env = dict(os.environ, DISPLAY=':99', GDK_BACKEND='x11')
def run(click):
    p = subprocess.Popen(['/home/claude/work4/build/gmenu', '--nofloating', '--solid', '-d', '900x300'],
                         stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, env=env, text=True)
    p.stdin.write("alpha\nbeta\ngamma\n"); p.stdin.flush()
    time.sleep(1.5)
    wid = subprocess.run("xdotool search --class gmenu | head -1", shell=True, capture_output=True, text=True, env=env).stdout.strip()
    subprocess.run(f"xdotool mousemove --window {wid} {click} 100 click 1", shell=True, env=env)
    try: out = p.communicate(timeout=4)[0].strip()
    except subprocess.TimeoutExpired: p.kill(); out = "TIMEOUT"
    return out
a = run(90)      # first cell
ok = a in ("alpha", "beta", "gamma")
print(("PASS" if ok else "FAIL"), "click launches an item:", a)

# a still mouse over an item must not pull the cursor back while keys navigate
def run_keys():
    p = subprocess.Popen(['/home/claude/work4/build/gmenu', '--nofloating', '--solid', '-d', '900x300'],
                         stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, env=env, text=True)
    p.stdin.write("alpha\nbeta\ngamma\ndelta\n"); p.stdin.flush()
    time.sleep(1.5)
    wid = subprocess.run("xdotool search --class gmenu | head -1", shell=True, capture_output=True, text=True, env=env).stdout.strip()
    subprocess.run(f"xdotool mousemove --window {wid} 90 100; sleep 0.3; xdotool mousemove --window {wid} 92 101; sleep 0.3", shell=True, env=env)
    subprocess.run("xdotool key Right Right Right; sleep 0.5; xdotool key Return", shell=True, env=env)
    try: return p.communicate(timeout=4)[0].strip()
    except subprocess.TimeoutExpired: p.kill(); return "TIMEOUT"
b = run_keys()
ok2 = b == "delta"
print(("PASS" if ok2 else "FAIL"), "keys win over a still pointer:", b)
print("ALL PASS" if (ok and ok2) else "FAILED")

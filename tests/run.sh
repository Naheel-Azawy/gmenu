#!/bin/sh
# Quick checks of gmenu alone (about two minutes). Needs Xvfb, xdotool and
# ImageMagick; starts Xvfb on :99 when it is not running.
#   sh tests/run.sh            all of them
#   sh tests/run.sh t13 t21    only these
cd "$(dirname "$0")" || exit 1
pgrep Xvfb >/dev/null || { (setsid sh ./xv.sh >/dev/null 2>&1 &); sleep 3; }
export DISPLAY=:99
[ $# -gt 0 ] || set -- t13 t15 t16 t17 t18 t19 t20 t21 t22 t23 t24 t25 t26 t27 t28 t29 t30 t31 t32
fail=0
for t in "$@"; do
	out=$(timeout 120 python3 "$t.py" 2>&1)
	if echo "$out" | grep -q "FAIL\|Traceback" || ! echo "$out" | grep -q "ALL PASS"; then
		echo "FAIL $t"; fail=1
	else
		echo "ok   $t"
	fi
done
exit $fail

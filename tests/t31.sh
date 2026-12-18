export DISPLAY=:99 GDK_BACKEND=x11 GM_BIN=/home/claude/work4/build/gmenu
eval "$("$GM_BIN" shell-lib)"
gm_start --nofloating --solid -d 900x500
ls /tmp/t31d | gm_show --layout ${LAY:-grid} --set base=/tmp/t31d --set fileicons=true --set dnd=files --set multi=true --set chrome=hidden --bind "ctrl-k emit"
sleep 2.5
W=$(xdotool search --class gmenu | head -1)

xdotool mousemove --window $W $1 $2 mousedown 1 sleep 0.3 mousemove --window $W $3 $4 sleep 0.3 mousemove --window $W $5 $6 sleep 0.4 mouseup 1
sleep 0.8; 
xdotool key ctrl+k
gm_wait_view; echo "marked: $(printf '%s' "$ev_vals" | tr '\n' ' ')"
gm_stop

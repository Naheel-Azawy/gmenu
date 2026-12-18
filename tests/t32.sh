export DISPLAY=:99 GDK_BACKEND=x11 GM_BIN=/home/claude/work4/build/gmenu
eval "$("$GM_BIN" shell-lib)"
gm_start --nofloating --solid -d ${WD:-600}x450
T=$(printf '\t')
{ printf ':: cmd=side-begin end=SE\n'; printf '/home%sHome%suser-home-symbolic%sPlaces\n/tmp%sTmp%sfolder-symbolic%sPlaces\nSE\n' "$T" "$T" "$T" "$T" "$T" "$T"; } >&3
gm_cmd tool id=sidebar kind=toggle do=toggle-sidebar icon=sidebar-show-symbolic
ls /tmp/rb | gm_show --layout grid --set base=/tmp/rb --set fileicons=true --set path=/tmp/rb --set preview="cat {}"
sleep 2.5
import -window root -crop ${WD:-600}x450+0+0 /tmp/so0.png
xdotool key F9; sleep 1
import -window root -crop ${WD:-600}x450+0+0 /tmp/so1.png
W=$(xdotool search --class gmenu | head -1)
xdotool mousemove --window $W 60 ${CY:-110} click 1; sleep 1
gm_wait_view; echo "event: $ev_kind $ev_key"
import -window root -crop 600x450+0+0 /tmp/so2.png
gm_stop

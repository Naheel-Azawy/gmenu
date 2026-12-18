#!/bin/sh
pgrep Xvfb >/dev/null && exit 0
rm -f /tmp/.X99-lock /tmp/.X11-unix/X99
(Xvfb :99 -screen 0 1920x1080x24 >/dev/null 2>&1 &)
sleep 2

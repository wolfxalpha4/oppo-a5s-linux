#!/bin/sh
xrdb -merge /root/.Xresources 2>/dev/null || true
xset s off -dpms 2>/dev/null || true

matchbox-panel &
matchbox-desktop &
matchbox-keyboard -d &
xterm -fa "DejaVu Sans Mono" -fs 11 &
exec matchbox-window-manager -use_titlebar yes
# To switch to Fluxbox instead of Matchbox, comment above and uncomment:
# exec fluxbox

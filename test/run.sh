#!/bin/bash
# run.sh <steps-script>: run a COPY of the shell in an invisible mango with two 1920x1080 outputs,
# its own D-Bus session and a fake Spotify. Steps run in bash and can use: ipc <target> <fn> <args>,
# grim, notify-send, mmsg, $SHOTS. Not isolated: "ipc brightness" changes the real backlight, and
# apply-theme's reload signal reaches real kitty windows. OVERLAY=<dir> lays changed files over the copy.
H=$(dirname "$(readlink -f "$0")"); X="$H/.xdg"
[ -f "$1" ] || { echo "usage: run.sh <steps-script>" >&2; exit 1; }
mkdir -p "$X/quickshell" "$X/mango" "$X/kitty" "$H/shots"
rm -rf "$X/quickshell/mangrove"; mkdir -p "$X/quickshell/mangrove"; tar -C ~/.config/quickshell/mangrove --exclude=./mango -cf - . | tar -C "$X/quickshell/mangrove" -xf -; cp -a ~/.config/mango/cfg "$X/mango/"; cp ~/.config/kitty/kitty.conf "$X/kitty/"; cp ~/.config/mango/mangrove-colors.conf "$X/mango/"
[ -n "$OVERLAY" ] && cp -r "$OVERLAY/." "$X/quickshell/mangrove/"
{ for f in input appearance layout misc rules keybinds; do echo "source = $X/mango/cfg/$f.conf"; done; echo "source = $X/mango/mangrove-colors.conf"; } > "$X/mango/test.conf"
unset WAYLAND_DISPLAY MANGO_INSTANCE_SIGNATURE DISPLAY
export XDG_CONFIG_HOME="$X" XDG_CACHE_HOME="$X/cache" SHOTS="$H/shots" QSP="$X/quickshell/mangrove" WLR_BACKENDS=headless WLR_HEADLESS_OUTPUTS=2 WLR_LIBINPUT_NO_DEVICES=1 STEPS="$(readlink -f "$1")" H
cat > "$X/inner.sh" <<'I'
#!/bin/bash
wlr-randr --output HEADLESS-1 --custom-mode 1920x1080 --pos 0,0 >/dev/null 2>&1; wlr-randr --output HEADLESS-2 --custom-mode 1920x1080 --pos 1920,0 >/dev/null 2>&1; sleep 0.3; mmsg dispatch focusmon,HEADLESS-1 >/dev/null
python3 "$H/fake-mpris.py" "file://$QSP/data/wallpapers/wallhaven-q27l5l.png" >/dev/null 2>&1 &
awww-daemon >/dev/null 2>&1 &
sleep 0.5; awww img "$QSP/data/wallpapers/river.jpg" --transition-type none >/dev/null 2>&1
qs -p "$QSP" >"$H/qs.log" 2>&1 &
QS=$!; sleep 3
ipc() { qs ipc --pid $QS call "$@"; }
source "$STEPS"
kill $QS; mmsg dispatch quit
I
chmod +x "$X/inner.sh"
timeout ${TIMEOUT:-60} dbus-run-session -- mango -c "$X/mango/test.conf" -s "$X/inner.sh" >"$H/mango.log" 2>&1
echo "exit $?"; grep -E 'TypeError|ReferenceError|Unable to assign|is not a type|ERROR|WARN' "$H/qs.log" | grep -vE 'textinput|svg.draw|WarningLevel|polkit|portal' | sed 's/\x1b\[[0-9;]*m//g' | sort | uniq -c | sort -rn | head -15

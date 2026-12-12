#!/bin/bash
# shots.sh: runs inside the installed VM's desktop (iso-test.py shots) and sends a screenshot of
# each scene back to the host, for the website. Only wallpapers Mangrove may share are kept, and
# nothing here knows anything about the machine running the test.
H=http://10.0.2.2:8123
Q="qs -c mangrove ipc call"
QSP=$HOME/.config/quickshell/mangrove
exec >/tmp/shots.log 2>&1
shot() { # name [wait]
    sleep "${2:-1.5}"
    grim -t png /tmp/shot.png && curl -fsS -T /tmp/shot.png "$H/shot/$1.png"
    echo "shot $1"
}
restart_shell() {
    pkill -x qs; sleep 1
    mmsg dispatch "spawn,qs -c mangrove" >/dev/null; sleep 5
}

# what the shell said at login, for when a scene comes out wrong
{ pgrep -a qs; echo; qs log -c mangrove -t 300 2>&1; echo; ls -la /run/user/$(id -u)/quickshell/by-id 2>&1; } > /tmp/qs.txt
curl -fsS -T /tmp/qs.txt "$H/shot/qs-log.txt"
$Q hello close
# the disk keeps what an earlier run left: no widgets until the player scene
$Q widgets clear >/dev/null
# the terminal this was typed into
pkill -x kitty
# the curated downloads are for personal use: off the screenshots
python3 - "$QSP/data/wallpapers" <<'PY'
import os, re, sys
d = sys.argv[1]
keep = {"SOURCES.md"}
for line in open(os.path.join(d, "SOURCES.md"), encoding="utf-8"):
    m = re.match(r"\|\s*([^|]+?)\s*\|(.*)", line)
    if m and re.search(r"fine for the ISO|can ship|ISO must carry", m[2]):
        keep.add(m[1])
for name in os.listdir(d):
    if name not in keep and not os.path.isdir(os.path.join(d, name)):
        os.remove(os.path.join(d, name))
PY
restart_shell

# the first-login screen, two of its pages
$Q hello page 0; shot hello 2
$Q hello page 1; shot hello-look
$Q hello close

# two windows to look at
mmsg dispatch "spawn,kitty sh -c 'fastfetch; exec bash'" >/dev/null; sleep 2
mmsg dispatch "spawn,kitty btop" >/dev/null; sleep 3

for theme in rose-pine-moon neutral mono catppuccin-mocha nord gruvbox-dark everforest; do
    "$QSP/scripts/apply-theme" "$theme" >/dev/null 2>&1
    sleep 4
    $Q menu toggle hub; shot "theme-$theme" 2
    $Q menu close
done
"$QSP/scripts/apply-theme" rose-pine-moon >/dev/null 2>&1; sleep 4

$Q menu toggle launcher; shot launcher; $Q menu close
$Q menu toggle keybinds; shot keybinds; $Q menu close
$Q settings page appearance; shot settings 3; $Q settings toggle; sleep 1
notify-send -a pacman "Updates installed" "12 packages, snapshot taken first"
notify-send -a Mangrove "Theme changed" "Rosé Pine Moon"
notify-send -a Helium "Download finished" "archlinux-x86_64.iso"
sleep 6
$Q panel toggle notifications; shot notifications; $Q panel toggle notifications
$Q canopy open fonts; shot canopy 8; $Q canopy toggle; sleep 1
$Q gallery themes; shot themes 3; $Q gallery close; sleep 1
$Q switcher next all; shot switcher 1.5; $Q switcher release; sleep 1

# a made-up player for the music card and widgets
curl -fsS "$H/fake-mpris.py" | sed 's/"Like You Do"/"Mangrove"/; s/\["BluNites"\]/["Demo track"]/; s/"Spotify"/"Music"/' > /tmp/player.py
python3 /tmp/player.py & sleep 3
# on an empty tag, so the windows don't cover the widgets
mmsg dispatch view,2 >/dev/null; sleep 1
for w in clock calendar system; do $Q widgets add $w >/dev/null; done
sleep 2
$Q player toggle; shot player 3; $Q player toggle

curl -fsS -T /tmp/shots.log "$H/shot/done.log"

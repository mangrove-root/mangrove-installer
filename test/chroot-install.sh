#!/bin/bash
# Runs the installer in a throwaway vanilla Arch chroot, in a user namespace, so it needs no sudo and
# can't touch this system. Then starts the installed desktop headless, with software rendering as
# in a VM with no 3D, and takes a screenshot. Takes a while: it downloads and installs everything.
#
#   ./chroot-install.sh          run it; results land in test/chroot-out
#   ./chroot-install.sh clean    remove the chroot (its files belong to mapped ids, so plain rm can't)
set -uo pipefail

H=$(cd "$(dirname "$(readlink -f "$0")")" && pwd)
R=$H/archroot
OUT=$H/chroot-out
RUN=${RUN:-$HOME/archiso/dist/mangrove-install.run}
TARBALL=$H/archlinux-bootstrap.tar.zst

if [[ ${1:-} = clean ]]; then
    exec unshare --map-auto --map-root-user rm -rf "$R" "$OUT" "$TARBALL"
fi

if [[ ${1:-} != inner ]]; then
    [[ -f $RUN ]] || { echo "no $RUN: run installer/make-installer first" >&2; exit 1; }
    [[ -f $TARBALL ]] || curl -fL --retry 3 -o "$TARBALL" https://geo.mirror.pkgbuild.com/iso/latest/archlinux-bootstrap-x86_64.tar.zst || exit 1
    mkdir -p "$OUT"
    exec unshare --map-auto --map-root-user --mount --pid --fork --kill-child "$0" inner
fi

if [[ ! -e $R/.ready ]]; then
    mkdir -p "$R"
    tar --zstd -xpf "$TARBALL" -C "$R" --strip-components=1 --numeric-owner || exit 1
    touch "$R/.ready"
fi

mount --bind "$R" "$R"
mount -t proc proc "$R/proc"
mount --rbind /dev "$R/dev"
mount --rbind /sys "$R/sys"
mount -t tmpfs tmpfs "$R/run"
mkdir -p "$R/out"
mount --bind "$OUT" "$R/out"
cp -L /etc/resolv.conf "$R/etc/resolv.conf"
cp "$RUN" "$R/mangrove-install.run"
chmod 755 "$R/mangrove-install.run"

as_root() { chroot "$R" /usr/bin/env -i PATH=/usr/local/bin:/usr/bin HOME=/root TERM=dumb "$@"; }

cat > "$R/etc/pacman.d/mirrorlist" <<'EOF'
Server = https://geo.mirror.pkgbuild.com/$repo/os/$arch
EOF
# a chroot has no keyring worth setting up, and pacman's sandbox doesn't work in a user namespace
sed -i -E 's/^#?SigLevel.*/SigLevel = Never/; s/^#?CheckSpace/#CheckSpace/; s/^#?DisableSandbox.*/DisableSandbox/' "$R/etc/pacman.conf"
grep -q '^DisableSandbox' "$R/etc/pacman.conf" || sed -i '/^\[options\]/a DisableSandbox' "$R/etc/pacman.conf"

if [[ -z ${SESSION_ONLY:-}${AGAIN:-} ]]; then
echo "=== base system, as archinstall's minimal profile leaves it"
as_root pacman -Sy --noconfirm --needed base sudo || exit 1
as_root sh -c 'id tester >/dev/null 2>&1 || useradd -m -G wheel -s /bin/bash tester'
printf 'tester ALL=(ALL) NOPASSWD: ALL\n' > "$R/etc/sudoers.d/tester"
chmod 440 "$R/etc/sudoers.d/tester"
fi
as_tester() { chroot "$R" /usr/bin/env -i PATH=/usr/local/bin:/usr/bin HOME=/home/tester USER=tester LOGNAME=tester TERM=dumb \
    setpriv --reuid="$(as_root id -u tester)" --regid="$(as_root id -g tester)" --init-groups "$@"; }

if [[ -z ${SESSION_ONLY:-}${AGAIN:-} ]]; then
echo "=== sudo in the namespace?"
as_tester sudo -n id || echo "SUDO DOES NOT WORK HERE"

echo "=== the installer"
mkdir -p "$R/boot/loader/entries"
printf 'title Arch\nlinux /vmlinuz-linux\noptions root=PARTUUID=abc rw\n' > "$R/boot/loader/entries/arch.conf"
as_tester sh -c 'cd /home/tester && /mangrove-install.run --yes --keyboard us --greeter'
echo "installer exit code: $?"
grep options "$R/boot/loader/entries/arch.conf"

echo "=== the result"
as_tester sh -c 'pacman -Q mangowm quickshell; ls -l /usr/local/bin/mango ~/.config/quickshell/mangrove/mango/out/mango; ~/.config/quickshell/mangrove/scripts/mango-patch status --short; ~/.config/quickshell/mangrove/scripts/greeter-install status; readlink /etc/systemd/system/display-manager.service; systemctl is-enabled NetworkManager bluetooth; grep -E "^xkb_rules_layout|^exec" ~/.config/mango/cfg/input.conf ~/.config/mango/cfg/autostart.conf; cat ~/.local/state/mangrove/install.log | grep -iE "warn|error|skipped|failed" | head -20'

echo "=== config check, session and login screen"
as_tester sh -c '/usr/bin/mango -c ~/.config/mango/config.conf -p 2>&1 | sed "s/\x1b\[[0-9;]*m//g" | grep -E "ERROR|Unknown|╰─" | head -20; echo "session config checked"'
as_root sh -c '/usr/bin/mango -c /etc/greetd/mangrove/mango.conf -p 2>&1 | sed "s/\x1b\[[0-9;]*m//g" | grep -E "ERROR|Unknown|╰─" | head -20; echo "greeter config checked"'

fi
if [[ -z ${SESSION_ONLY:-} ]]; then
echo "=== the uninstaller"
as_tester sh -c 'cd /home/tester && /mangrove-install.run --uninstall --yes'
echo "uninstaller exit code: $?"
as_tester sh -c 'grep options /boot/loader/entries/arch.conf; ls /usr/local/bin/mango /etc/greetd/mangrove /var/lib/mangrove-greeter /etc/mangrove-quiet-boot ~/.config/quickshell/mangrove ~/.config/mango ~/.local/share/icons/Papirus 2>&1 | sed "s/^ls: cannot access/gone:/"; readlink /etc/systemd/system/display-manager.service || echo "no login manager"; pacman -Q mangowm quickshell greetd networkmanager curl 2>&1; ls ~/.config ~/.local/state/mangrove ~/.local/state/mangrove/removed/*'

echo "=== the installer again"
as_tester sh -c 'cd /home/tester && /mangrove-install.run --yes --keyboard us --greeter'
echo "second install exit code: $?"
grep options "$R/boot/loader/entries/arch.conf"
as_tester sh -c '~/.config/quickshell/mangrove/scripts/mango-patch status --short; pacman -Q mangowm'

fi
echo "=== the desktop, headless"
chmod 777 "$OUT"
mkdir -p "$R/run/user/1000"
as_root chown tester:tester /run/user/1000
as_root chmod 700 /run/user/1000
cat > "$R/home/tester/session-test.sh" <<'EOF'
#!/bin/bash
export XDG_RUNTIME_DIR=/run/user/1000 WLR_BACKENDS=headless WLR_HEADLESS_OUTPUTS=1 WLR_LIBINPUT_NO_DEVICES=1
export WLR_RENDERER_ALLOW_SOFTWARE=1 WLR_NO_HARDWARE_CURSORS=1 LIBGL_ALWAYS_SOFTWARE=1 XDG_SESSION_TYPE=wayland
/usr/local/bin/mango > /out/mango.log 2>&1 &
mango=$!
sleep 25
export WAYLAND_DISPLAY=$(basename "$(ls /run/user/1000/wayland-* | grep -v lock | head -1)")
echo "wayland: $WAYLAND_DISPLAY"
pgrep -a mango | cut -c1-80; pgrep -a qs | cut -c1-80; pgrep -a awww | cut -c1-80
mmsg -g 2>&1 | head -8
grim /out/desktop.png && echo "screenshot taken"
log=$(ls -t /run/user/1000/quickshell/by-id/*/log.qslog 2>/dev/null | head -1)
[ -n "$log" ] && qs log "$log" --no-color 2>/dev/null | tail -60 > /out/qs.log
kill "$mango"
EOF
chmod +x "$R/home/tester/session-test.sh"
as_tester dbus-run-session /home/tester/session-test.sh
echo "=== the login screen, headless"
mkdir -p "$R/run/user/greeter"
as_root chown greeter:greeter /run/user/greeter
cat > "$R/run/greeter-test.sh" <<'EOF2'
#!/bin/bash
export XDG_RUNTIME_DIR=/run/user/greeter WLR_BACKENDS=headless WLR_HEADLESS_OUTPUTS=1 WLR_LIBINPUT_NO_DEVICES=1
export WLR_RENDERER_ALLOW_SOFTWARE=1 WLR_NO_HARDWARE_CURSORS=1 LIBGL_ALWAYS_SOFTWARE=1 HOME=/var/cache/mangrove-greeter
/usr/bin/mango -c /etc/greetd/mangrove/mango.conf -s /etc/greetd/mangrove/session.sh > /out/greeter-mango.log 2>&1 &
mango=$!
sleep 15
export WAYLAND_DISPLAY=$(basename "$(ls /run/user/greeter/wayland-* | grep -v lock | head -1)")
grim /out/greeter.png && echo "greeter screenshot taken"
kill "$mango"
EOF2
chmod 755 "$R/run/greeter-test.sh"
chroot "$R" /usr/bin/env -i PATH=/usr/local/bin:/usr/bin TERM=dumb setpriv --reuid="$(as_root id -u greeter)" --regid="$(as_root id -g greeter)" --init-groups dbus-run-session /run/greeter-test.sh
cp "$R/home/tester/.local/state/mangrove/install.log" "$OUT/install.log" 2>/dev/null
echo "=== done"

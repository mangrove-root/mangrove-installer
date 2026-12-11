#!/bin/bash
# Runs installer/quiet-boot against a real kernel and mkinitcpio in a throwaway Arch chroot: checks the
# fsck hook lands in the boot image, and comes out again. Needs no sudo. Results print; `clean` removes it.
set -uo pipefail
H=$(cd "$(dirname "$(readlink -f "$0")")" && pwd)
R=$H/qbroot
TARBALL=$H/archlinux-bootstrap.tar.zst
QB=$HOME/archiso/installer/quiet-boot

[[ ${1:-} = clean ]] && exec unshare --map-auto --map-root-user rm -rf "$R" "$TARBALL"
if [[ ${1:-} != inner ]]; then
    [[ -f $TARBALL ]] || curl -fL --retry 3 -o "$TARBALL" https://geo.mirror.pkgbuild.com/iso/latest/archlinux-bootstrap-x86_64.tar.zst || exit 1
    exec unshare --map-auto --map-root-user --mount --pid --fork --kill-child "$0" inner
fi
if [[ ! -e $R/.ready ]]; then
    mkdir -p "$R"
    tar --zstd -xpf "$TARBALL" -C "$R" --strip-components=1 --numeric-owner || exit 1
    touch "$R/.ready"
fi
mount --bind "$R" "$R"; mount -t proc proc "$R/proc"; mount --rbind /dev "$R/dev"; mount --rbind /sys "$R/sys"; mount -t tmpfs tmpfs "$R/run"
cp -L /etc/resolv.conf "$R/etc/resolv.conf"
cp "$QB" "$R/quiet-boot"; chmod 755 "$R/quiet-boot"
in_root() { chroot "$R" /usr/bin/env -i PATH=/usr/local/bin:/usr/bin HOME=/root TERM=dumb "$@"; }
echo 'Server = https://geo.mirror.pkgbuild.com/$repo/os/$arch' > "$R/etc/pacman.d/mirrorlist"
sed -i -E 's/^#?SigLevel.*/SigLevel = Never/; s/^#?CheckSpace/#CheckSpace/' "$R/etc/pacman.conf"
grep -q '^DisableSandbox' "$R/etc/pacman.conf" || sed -i '/^\[options\]/a DisableSandbox' "$R/etc/pacman.conf"
in_root pacman -Sy --noconfirm --needed base sudo python mkinitcpio linux 2>&1 | tail -2
# as archinstall leaves a fresh install
sed -i 's/^HOOKS=.*/HOOKS=(base udev modconf block filesystems fsck)/' "$R/etc/mkinitcpio.conf"
sed -i 's/^PRESETS=.*/PRESETS=(default)/' "$R/etc/mkinitcpio.d/linux.preset"
mkdir -p "$R/boot/loader/entries"; printf 'title Arch\nlinux /vmlinuz-linux\noptions root=PARTUUID=abc rw\n' > "$R/boot/loader/entries/arch.conf"
look() { in_root sh -c 'lsinitcpio /boot/initramfs-linux.img | grep -E "^hooks/" | tr "\n" " "; echo; mkdir -p /x; cd /x; lsinitcpio -x /boot/initramfs-linux.img config; grep ^HOOKS config; grep options /boot/loader/entries/arch.conf; ls /etc/initcpio/hooks /etc/mkinitcpio.conf.d'; }
echo "=== on"; in_root /quiet-boot on; echo "exit $?"; look
echo "=== on again"; in_root /quiet-boot on; echo "exit $?"
echo "=== off"; in_root /quiet-boot off; echo "exit $?"; look

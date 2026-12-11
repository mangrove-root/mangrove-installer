#!/bin/bash
# What the finished system looks like, from inside it. Sent back to the machine running the test.
exec > /tmp/check.txt 2>&1
P=test123
echo "=== system"; uname -r; cat /proc/cmdline; findmnt -no SOURCE,FSTYPE,OPTIONS /; findmnt -no SOURCE,FSTYPE /boot; lsblk -f | cut -c1-70
btrfs subvolume list / 2>/dev/null || echo "$P" | sudo -S -p '' btrfs subvolume list /
echo "=== failed units"; systemctl --failed --no-legend; systemctl --user --failed --no-legend
echo "=== sudo"; sudo -k; sudo -n true 2>&1 | head -1; echo "$P" | sudo -S -p '' ls /etc/sudoers.d/; echo "$P" | sudo -S -p '' cat /etc/sudoers.d/10-wheel
echo "=== swap"; zramctl; swapon --show
echo "=== audio"; systemctl --user is-active pipewire wireplumber pipewire-pulse; wpctl status 2>&1 | sed -n 1,12p
echo "=== brightness"; command -v brightnessctl; brightnessctl -l 2>&1 | head -4
echo "=== network"; systemctl is-active NetworkManager bluetooth power-profiles-daemon systemd-timesyncd greetd; timedatectl | sed -n 4,6p
echo "=== locale, keyboard"; cat /etc/locale.conf /etc/vconsole.conf /etc/hostname; grep xkb_rules_layout ~/.config/mango/cfg/input.conf
echo "=== packages"; pacman -Q linux mesa pipewire wireplumber kitty helium-browser-bin yay-bin mangowm quickshell exfatprogs ntfs-3g btrfs-progs brightnessctl sof-firmware linux-firmware udisks2 zram-generator intel-ucode amd-ucode qemu-guest-agent 2>&1
echo "=== mirrors"; grep -c '^Server' /etc/pacman.d/mirrorlist; grep -m2 '^Server' /etc/pacman.d/mirrorlist; grep -E '^ParallelDownloads|^Color' /etc/pacman.conf
echo "=== mango"; ls -l ~/.config/quickshell/mangrove/mango/out/mango; readlink /proc/$(pgrep -x mango | head -1)/exe
echo "=== gtk"; gsettings get org.gnome.desktop.interface gtk-theme; gsettings get org.gnome.desktop.interface color-scheme; gsettings get org.gnome.desktop.interface icon-theme; cat ~/.config/gtk-3.0/settings.ini 2>&1 | head -8; ls /usr/share/themes | head; echo "XDG_CURRENT_DESKTOP=$XDG_CURRENT_DESKTOP GTK_THEME=${GTK_THEME:-} DBUS=${DBUS_SESSION_BUS_ADDRESS:-}"; pgrep -a xdg-desktop-por | cut -c1-60
echo "=== helium"; cat ~/.config/helium-browser-flags.conf ~/.config/mimeapps.list; xdg-settings get default-web-browser; python3 -c "
import json,os
d=json.load(open(os.path.expanduser('~/.config/net.imput.helium/Default/Preferences')))
print('extensions.theme',d.get('extensions',{}).get('theme')); print('browser.theme',d.get('browser',{}).get('theme')); print('keys',len(d))"; ls -la ~/.config/net.imput.helium/ | head -5; grep -c . /var/log/mangrove-install.log; grep -c test123 /var/log/mangrove-install.log
echo "=== snapshots"; echo "$P" | sudo -S -p '' snapper list; systemctl is-enabled snapper-timeline.timer snapper-cleanup.timer limine-snapper-sync.service; pacman -Q snapper snap-pac limine limine-mkinitcpio-hook limine-snapper-sync 2>&1
echo "=== limine"; echo "$P" | sudo -S -p '' cat /boot/limine.conf | head -40; efibootmgr | head -6; cat /etc/default/limine; cat /etc/mkinitcpio.conf.d/*
echo "=== first boot job"; systemctl is-active mangrove-limine.service; ls /var/lib/mangrove; echo "$P" | sudo -S -p '' tail -n 15 /var/log/mangrove-limine.log; free -m | sed -n 2p
curl -fsS -m 5 -T /tmp/check.txt http://10.0.2.2:8123/check

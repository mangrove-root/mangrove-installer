# Mangrove installer

Installs Mangrove, the [shell](https://github.com/mangrove-root/shell) and [dots](https://github.com/mangrove-root/dots), in two ways:

- **On an installed Arch or CachyOS system:** run `mangrove-install.run` as your normal user.
- **From the Arch live ISO:** run the same file there. It asks a few questions on styled screens,
  erases the disk you pick, and installs Arch with drivers for your hardware, then Mangrove on top.
  btrfs installs get snapshots, and on UEFI you can boot into them from Limine's menu.

`installer/make-installer` builds the file from the shell and dotfiles on this machine. That build
holds wallpapers and icon themes whose licences don't allow sharing, so it's for your own machines.

`test/` boots the real Arch ISO in a VM, presses through every screen, installs, reboots and checks
the result (`test/iso-test.py`), and also runs the installer in a throwaway chroot.

Licensed under the GPL 3.0.

#!/usr/bin/env python3
"""Tests mangrove-install.run for real: boots the Arch ISO in a VM with a blank disk, presses the keys
on each screen, runs the whole install, reboots into the result and logs in. Screenshots land in
test/iso/shots. Nothing here touches this machine's disks.

  ./iso-test.py [uefi|bios]         from a blank disk; takes as long as the downloads do
  ./iso-test.py boot [uefi|bios]    only boots the finished disk again, logs in and checks it
  ./iso-test.py again [uefi|bios]   on the finished disk: runs the installer's screens as a user would
  FS=ext4 ./iso-test.py bios        picks ext4 instead of btrfs
"""
import http.server, json, os, shutil, socket, subprocess, sys, threading, time
from pathlib import Path

HERE = Path(__file__).resolve().parent
W = HERE / "iso"
SHOTS = W / "shots"
# the Arch ISO, from ARCH_ISO or your downloads folder
ISO = Path(os.environ["ARCH_ISO"]) if os.environ.get("ARCH_ISO") else Path(subprocess.run(["xdg-user-dir", "DOWNLOAD"], capture_output=True, text=True).stdout.strip() or Path.home() / "Downloads") / "archlinux-x86_64.iso"
RUN = Path.home() / "archiso/dist/mangrove-install.run"
PORT = 8123
USER, PASSWORD = "tester", "test123"
args = sys.argv[1:]
only_boot = bool(args) and args[0] == "boot"
again = bool(args) and args[0] == "again"
if only_boot or again:
    args = args[1:]
firmware = args[0] if args else "uefi"
LOG = W / "install.log"

QCODES = {" ": "spc", "-": "minus", ".": "dot", "/": "slash", "_": "shift-minus", "\n": "ret", ":": "shift-semicolon", "|": "shift-backslash"}

class Handler(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_GET(self):
        if self.path == "/auto.sh":
            body = AUTO.encode()
            self.send_response(200); self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)
        elif self.path == "/check.sh":
            body = (W / "check.sh").read_bytes()
            self.send_response(200); self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)
        elif self.path == "/m.run":
            self.send_response(200); self.send_header("Content-Length", str(RUN.stat().st_size)); self.end_headers()
            with open(RUN, "rb") as f: shutil.copyfileobj(f, self.wfile)
        else:
            self.send_error(404)
    def do_PUT(self):
        target = W / "check.txt" if self.path == "/check" else LOG
        target.write_bytes(self.rfile.read(int(self.headers["Content-Length"])))
        self.send_response(200); self.send_header("Content-Length", "0"); self.end_headers()

# runs on the live ISO's first console; the log comes back here so the test can follow it
AUTO = f"""#!/bin/bash
curl -fsS -o /tmp/m.run http://10.0.2.2:{PORT}/m.run
(while sleep 4; do [ -f /tmp/mangrove-install.log ] && curl -fsS -m 3 -T /tmp/mangrove-install.log http://10.0.2.2:{PORT}/log; done) >/dev/null 2>&1 &
bash /tmp/m.run
"""

class VM:
    def __init__(self, extra):
        self.sock = str(W / "qmp.sock")
        if os.path.exists(self.sock): os.unlink(self.sock)
        cmd = ["qemu-system-x86_64", "-enable-kvm", "-machine", "q35,accel=kvm", "-cpu", "host", "-smp", "4", "-m", "6144",
               "-drive", f"file={W}/disk.qcow2,format=qcow2,if=virtio", "-vga", "virtio", "-display", "none",
               "-netdev", "user,id=net0", "-device", "virtio-net-pci,netdev=net0", "-usb", "-device", "usb-tablet", "-no-reboot",
               "-qmp", f"unix:{self.sock},server=on,wait=off"]
        if firmware == "uefi":
            cmd += ["-drive", "if=pflash,format=raw,readonly=on,file=/usr/share/edk2/x64/OVMF_CODE.4m.fd",
                    "-drive", f"if=pflash,format=raw,file={W}/vars.fd"]
        self.p = subprocess.Popen(cmd + extra, stdout=subprocess.DEVNULL, stderr=open(W / "qemu.err", "w"))
        for _ in range(100):
            if os.path.exists(self.sock): break
            time.sleep(.05)
        time.sleep(.2)
        self.s = socket.socket(socket.AF_UNIX); self.s.connect(self.sock); self.r = self.s.makefile(); self.r.readline()
        self.cmd("qmp_capabilities")

    def cmd(self, name, **a):
        self.s.sendall(json.dumps({"execute": name, "arguments": a}).encode() + b"\n")
        while True:
            m = json.loads(self.r.readline())
            if "return" in m or "error" in m: return m

    def shot(self, name):
        ppm = W / "t.ppm"
        self.cmd("screendump", filename=str(ppm))
        time.sleep(.2)
        subprocess.run(["magick", str(ppm), str(SHOTS / f"{name}.png")], check=False)

    def key(self, *keys, wait=.5):
        for k in keys:
            self.cmd("send-key", keys=[{"type": "qcode", "data": q} for q in k.split("-")])
            time.sleep(.06)
        time.sleep(wait)

    def type(self, text, wait=.5):
        for c in text:
            # capitals as shift and the letter: QEMU's key names are lower case
            self.key(QCODES.get(c, f"shift-{c.lower()}" if c.isupper() else c), wait=0)
        time.sleep(wait)

    def alive(self): return self.p.poll() is None

def walk_the_screens(vm):
    """Every screen by hand, with a look at going back, then the real answers."""
    vm.shot("01-welcome")
    vm.key("ret"); vm.shot("02-keyboard")
    vm.type("us"); vm.shot("02b-keyboard-filter")
    vm.key("ret", wait=3)                    # the network is up, so it goes straight to the disk
    vm.shot("03-disk")
    vm.key("esc", wait=1); vm.shot("03b-back-to-keyboard")
    vm.key("ret", wait=3); vm.shot("03c-disk-again")
    vm.key("ret"); vm.shot("04-fs")
    if os.environ.get("FS") == "ext4":
        vm.key("down")
    vm.key("ret"); vm.shot("05-kernel")
    vm.key("ret"); vm.shot("06-username")
    vm.type("Bad Name"); vm.key("ret"); vm.shot("06b-username-refused")
    vm.key(*["backspace"] * 8); vm.type(USER); vm.key("ret"); vm.shot("07-password")
    vm.type(PASSWORD); vm.shot("07b-password-typed"); vm.key("ret")
    vm.type(PASSWORD); vm.key("ret"); vm.shot("08-hostname")
    vm.key("ret", wait=1); vm.shot("09-timezone")
    vm.type("stockh"); vm.shot("09b-timezone-filter"); vm.key("ret"); vm.shot("10-language")
    vm.key("ret"); vm.shot("11-review")
    vm.type("nope"); vm.key("ret"); vm.shot("11b-review-refused")
    if os.environ.get("SCREENS_ONLY"):
        return
    vm.key(*["backspace"] * 4); vm.type("erase"); vm.shot("11c-review-typed"); vm.key("ret", wait=2)

def install():
    W.mkdir(exist_ok=True); SHOTS.mkdir(exist_ok=True)
    disk = W / "disk.qcow2"
    disk.unlink(missing_ok=True)
    subprocess.run(["qemu-img", "create", "-q", "-f", "qcow2", str(disk), "40G"], check=True)
    if firmware == "uefi":
        shutil.copy("/usr/share/edk2/x64/OVMF_VARS.4m.fd", W / "vars.fd")
    for name in ("vmlinuz-linux", "initramfs-linux.img"):
        subprocess.run(["bsdtar", "-xf", str(ISO), "-C", str(W), "--strip-components=3", f"arch/boot/x86_64/{name}"], check=True)
    uuid = subprocess.run(["bsdtar", "-xOf", str(ISO), "loader/entries/01-archiso-linux.conf"], capture_output=True, text=True).stdout
    uuid = uuid.split("archisosearchuuid=")[1].split()[0]
    vm = VM(["-cdrom", str(ISO), "-kernel", str(W / "vmlinuz-linux"), "-initrd", str(W / "initramfs-linux.img"),
             "-append", f"archisobasedir=arch archisosearchuuid={uuid} script=http://10.0.2.2:{PORT}/auto.sh"])
    print("booting the ISO", flush=True)
    time.sleep(35)
    vm.shot("00-boot")
    walk_the_screens(vm)
    if os.environ.get("SCREENS_ONLY"):
        vm.cmd("quit"); vm.p.wait(30)
        return
    print("install running", flush=True)
    start = time.time(); n = 0; last = 0; last_change = time.time()
    while vm.alive() and time.time() - start < 2400:
        time.sleep(15); n += 1
        vm.shot(f"20-progress-{n:03d}")
        size = LOG.stat().st_size if LOG.exists() else 0
        if size != last:
            last = size; last_change = time.time()
        text = LOG.read_text(errors="replace") if LOG.exists() else ""
        section = text.rsplit("=== ", 1)[-1].split("\n", 1)[0] if text else ""
        print(f"{int(time.time()-start):5d}s  {size:9d} bytes  {section}", flush=True)
        if section == "Finishing" or time.time() - last_change > 200:
            break
    time.sleep(20)
    vm.shot("30-end")
    print("the end of the install, after", int(time.time() - start), "s", flush=True)
    vm.key("ret", wait=25)                  # restart, which ends QEMU because of -no-reboot
    if vm.alive():
        vm.shot("31-still-up")
        vm.cmd("quit")
    vm.p.wait(30)

def boot():
    vm = VM([])
    print("booting the installed system", flush=True)
    start = time.time(); last = None; n = 0; frames = W / "bootframes"
    shutil.rmtree(frames, ignore_errors=True); frames.mkdir()
    import hashlib
    while time.time() - start < 40 and vm.alive():
        ppm = W / "f.ppm"
        if "error" in vm.cmd("screendump", filename=str(ppm)):
            time.sleep(.02); continue
        d = ppm.read_bytes(); h = hashlib.md5(d).hexdigest()
        if h != last:
            shutil.copy(ppm, frames / f"{n:04d}-{time.time()-start:06.2f}.ppm"); last = h; n += 1
    vm.shot("40-login")
    vm.type(PASSWORD); vm.shot("41-password"); vm.key("ret", wait=25)
    vm.shot("42-desktop")
    vm.key("meta_l-b", wait=25); vm.shot("43-helium")
    # the browser has written its settings by now; a terminal reports the whole system back
    vm.key("meta_l-ret", wait=6); vm.shot("44-terminal")
    (W / "check.txt").unlink(missing_ok=True)
    vm.type(f"curl -s 10.0.2.2:{PORT}/check.sh | bash\n", wait=20)
    vm.shot("45-terminal-after")
    wait = int(os.environ.get("FIRSTBOOT_WAIT", "0"))
    if wait:
        # the first boot's own jobs, such as building Limine's tools, then the report again
        time.sleep(wait)
        shutil.copy(W / "check.txt", W / "check-first.txt")
        vm.type(f"curl -s 10.0.2.2:{PORT}/check.sh | bash\n", wait=20)
        vm.shot("46-terminal-later")
    # sudo may not ask: the VM can be gone before the password goes in
    try:
        vm.type("sudo poweroff\n", wait=2); vm.type(PASSWORD + "\n", wait=15)
        if vm.alive():
            vm.cmd("quit")
    except (BrokenPipeError, ConnectionResetError):
        pass
    vm.p.wait(30)
    print("frames", n, flush=True)

def run_again():
    """The same file on the installed system: its own screens in a terminal, and a second install over the first."""
    vm = VM([])
    time.sleep(30)
    vm.type(PASSWORD + "\n", wait=20)
    vm.key("meta_l-ret", wait=6)
    vm.type(f"curl -s -o m.run 10.0.2.2:{PORT}/m.run\n", wait=6)
    vm.type("bash m.run\n", wait=8); vm.shot("50-again-welcome")
    vm.key("ret"); vm.shot("51-again-keyboard")
    vm.key("ret"); vm.shot("52-again-login-screen")
    vm.key("ret", wait=4); vm.shot("53-again-sudo")
    vm.type(PASSWORD + "\n", wait=240); vm.shot("54-again-end")
    vm.type("tail -n 4 .local/state/mangrove/install.log\n", wait=3); vm.shot("55-again-log")
    vm.cmd("quit")
    vm.p.wait(30)

if __name__ == "__main__":
    server = http.server.ThreadingHTTPServer(("127.0.0.1", PORT), Handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    if again:
        run_again()
        sys.exit(0)
    if not only_boot:
        install()
    if os.environ.get("SCREENS_ONLY"):
        sys.exit(0)
    boot()
    print("done", flush=True)

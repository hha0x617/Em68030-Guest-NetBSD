# Framebuffer Display Setup Guide (NetBSD)

This guide explains how to set up the framebuffer display, framebuffer console,
and X Window System on the Em68030 emulator's NetBSD guest.

## Prerequisites

- Emulator framebuffer enabled in Settings → Framebuffer (see [Em68030_WinUI3Cpp](https://github.com/hha0x617/Em68030_WinUI3Cpp) or [Em68030_CsWPF](https://github.com/hha0x617/Em68030_CsWPF))
- **Kernel**: MVME147_FB (with genfb, wskbd, wsmouse drivers) — from [Releases](https://github.com/hha0x617/Em68030-Guest-NetBSD/releases) or built from source (see [README](../README.md))
- **Disk space**: At least 2 GB (use `expand-netbsd-disk` if needed)

## Part 1: Device Nodes and Framebuffer Console

After booting with the MVME147_FB kernel, the following one-time setup is required
to create wscons device nodes and enable the framebuffer login terminal.

### Create device nodes

```sh
cd /dev
mknod ttyE0 c 210 0
mknod wskbd0 c 211 0
mknod wsmouse0 c 212 0
mknod wsmouse1 c 212 1
mknod wsmux0 c 213 0
mknod wsmux1 c 213 1
chmod 666 ttyE0 wskbd0 wsmouse0 wsmouse1 wsmux0 wsmux1
```

| Device | Major | Minor | Description |
|--------|-------|-------|-------------|
| `/dev/ttyE0` | 210 | 0 | Framebuffer terminal (wsdisplay) |
| `/dev/wskbd0` | 211 | 0 | Keyboard |
| `/dev/wsmouse0` | 212 | 0 | Mouse — absolute coordinates (X Window System) |
| `/dev/wsmouse1` | 212 | 1 | Mouse — relative coordinates |
| `/dev/wsmux0` | 213 | 0 | Keyboard multiplexer |
| `/dev/wsmux1` | 213 | 1 | Mouse multiplexer |

### Enable framebuffer login terminal

Add the following line to `/etc/ttys`:

```
ttyE0   "/usr/libexec/getty Pc"   vt100   on  secure
```

Then reload:

```sh
kill -HUP 1
```

A login prompt will appear on the framebuffer window.

### Console architecture

- **Serial (zstty0)** — Main console. Receives kernel boot messages. Used for primary access.
- **Framebuffer (ttyE0)** — Sub-console. Independent login terminal via wscons/wsdisplay.
  Does not receive kernel messages (by design — serial remains the kernel console).

NetBSD supports only a single kernel console device. Setting the framebuffer as console
would disable the serial port entirely. The current design keeps both usable by making
the framebuffer a non-console wsdisplay terminal.

## Part 2: X Window System

X Window System provides a graphical desktop environment on the framebuffer.
The official NetBSD/mvme68k release does not include Xorg, so a custom-built
Xorg server with the `wsfb` driver is required.

### Prerequisites

- Device nodes created (Part 1)
- **X11 base sets**: xbase, xcomp, xetc, xfont, xserver from the NetBSD release
- **Xorg server**: `xserver-wsfb-mvme68k-<hash>.tgz` from [Releases](https://github.com/hha0x617/Em68030-Guest-NetBSD/releases), or `xserver-wsfb-mvme68k.tgz` from a local build (see [xorg/](../xorg/))

### Step 1: Install X11 base sets

Transfer the sets to the guest via CD-ROM:

```sh
mount -t cd9660 /dev/cd0a /mnt
cd /
for set in xbase xcomp xetc xfont xserver; do
    tar xpzf /mnt/${set}.tgz
    echo "${set} done"
done
umount /mnt
```

### Step 2: Install Xorg server with wsfb driver

Transfer the Xorg server package via CD-ROM and extract:

```sh
mount -t cd9660 /dev/cd0a /mnt
cd /
tar xpzf /mnt/xserver-wsfb-mvme68k*.tgz
umount /mnt
ln -s /usr/X11R7/bin/Xorg /usr/X11R7/bin/X
```

> **Note**: The filename is `xserver-wsfb-mvme68k.tgz` for local builds, or `xserver-wsfb-mvme68k-<hash>.tgz` for release downloads. The wildcard `*` matches both.

### Step 3: Create xorg.conf

```sh
cat > /etc/X11/xorg.conf << 'EOF'
Section "ServerFlags"
    Option "AutoAddDevices" "false"
EndSection

Section "ServerLayout"
    Identifier   "Layout0"
    Screen       "Screen0"
    InputDevice  "Keyboard0" "CoreKeyboard"
    InputDevice  "Mouse0"    "CorePointer"
EndSection

Section "InputDevice"
    Identifier  "Keyboard0"
    Driver      "kbd"
    Option      "Protocol" "wskbd"
    Option      "Device"   "/dev/wskbd0"
EndSection

Section "InputDevice"
    Identifier  "Mouse0"
    Driver      "mouse"
    Option      "Protocol" "wsmouse"
    Option      "Device"   "/dev/wsmouse0"
EndSection

Section "Device"
    Identifier  "Card0"
    Driver      "wsfb"
    Option      "device"   "/dev/ttyE0"
    Option      "HWCursor" "false"
EndSection

Section "Screen"
    Identifier  "Screen0"
    Device      "Card0"
    DefaultDepth 16
    SubSection "Display"
        Depth   16
        Modes   "1024x768"
    EndSubSection
EndSection
EOF
```

Key settings:
- **`AutoAddDevices false`** — Prevents hotplug from disabling kbd/mouse drivers
- **`HWCursor false`** — Required for Em68030's virtual framebuffer
- **`/dev/ttyE0`** — Explicit wsdisplay device path

### Step 4: Start X

```sh
startx
```

X should start on the framebuffer window with a basic X cursor.

## Troubleshooting

### No display on framebuffer window

- Verify the emulator's framebuffer is enabled in Settings → Framebuffer
- Verify you are using the MVME147_FB kernel (not GENERIC)
- Check `dmesg | grep genfb` for framebuffer detection

### Login prompt does not appear on framebuffer

- Verify `/etc/ttys` contains the `ttyE0` entry
- Verify device nodes exist: `ls -la /dev/ttyE0 /dev/wskbd0`
- Run `kill -HUP 1` to reload ttys

### X server fails to start

- Check the log: `cat /var/log/Xorg.0.log | grep EE`
- Verify X11 base sets are installed: `ls /usr/X11R7/bin/xterm`
- Verify Xorg server is installed: `ls /usr/X11R7/bin/Xorg`
- Verify symlink exists: `ls -la /usr/X11R7/bin/X`

### Keyboard/mouse do not work in X

- Verify `AutoAddDevices false` is set in xorg.conf
- Verify device nodes exist: `ls -la /dev/wskbd0 /dev/wsmouse0`
- Check Xorg.0.log for input device errors

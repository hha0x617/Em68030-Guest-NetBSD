# Em68030-Guest-NetBSD

Guest-side NetBSD kernel patches, drivers, and configurations for the
[Em68030](https://github.com/hha0x617/Em68030_WinUI3Cpp) MC68030/MVME147 emulator.

## License

This repository is licensed under the 2-clause BSD license. See [LICENSE](LICENSE) for details.

The emulator itself is licensed under Apache License 2.0 in separate repositories
([Em68030_WinUI3Cpp](https://github.com/hha0x617/Em68030_WinUI3Cpp),
[Em68030_CsWPF](https://github.com/hha0x617/Em68030_CsWPF)).

## Pre-built Binaries

Pre-built kernel images are available on the
[Releases](https://github.com/hha0x617/Em68030-Guest-NetBSD/releases) page.

Download `netbsd-*` and load it in the emulator via **File > Open ELF**.

## Features

- **Framebuffer display** — 1024x768x16bpp graphical console via `genfb(4)` / `wsdisplay(4)`
- **Keyboard input** — wscons keyboard via `wskbd(4)` with US keymap (AT Set 1 compatible)
- **Mouse input** — Absolute coordinates for X Window System + relative coordinates for gpm
- **Dual console** — Serial console (main) and framebuffer console (sub) work independently

## Contents

### drivers/

| Directory | File | Description |
|-----------|------|-------------|
| `em68030fb/` | `em68030fb.c` | Framebuffer driver — reads EMFB registers at `$FFFE8000`, maps VRAM, attaches `genfb(4)` |
| `em68030input/` | `em68030kbd.c` | Keyboard driver — polls EMKM event FIFO at `$FFFE9000`, translates Linux KEY_* to AT scancodes |
| `em68030input/` | `em68030mouse.c` | Mouse driver — absolute position polling + relative delta delivery via `wsmouse(4)` |

### patches/

| File | Description |
|------|-------------|
| `01-files-mvme68k.patch` | Registers em68030fb, emkbd, and emmouse devices in `files.mvme68k` |
| `02-mainbus-emfb.patch` | Adds emkbd, emmouse, and genfb to the MVME147 mainbus device list |
| `03-intiotop147-extend.patch` | Extends INTIOTOP147 from `0xFFFE5000` to `0xFFFEA000` to include EMFB/EMKM I/O range |
| `04-majors-ws.patch` | Adds wscons device major numbers (`majors.ws`) to mvme68k |

### configs/

- **MVME147_FB** — Kernel configuration with framebuffer, keyboard, mouse, and wscons support

## Guest Setup

After booting with the MVME147_FB kernel, the following one-time setup is required
on the guest to create wscons device nodes and enable the framebuffer login terminal.

### 1. Create device nodes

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
| `/dev/wsmouse1` | 212 | 1 | Mouse — relative coordinates (gpm) |
| `/dev/wsmux0` | 213 | 0 | Keyboard multiplexer |
| `/dev/wsmux1` | 213 | 1 | Mouse multiplexer |

### 2. Enable framebuffer login terminal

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

## X Window System

The `xorg/` directory contains build scripts for the Xorg server with `wsfb` driver.
The official NetBSD/mvme68k release does not include Xorg, so it is cross-compiled
with patches to enable the server for this platform.

Pre-built binaries are available on the
[Releases](https://github.com/hha0x617/Em68030-Guest-NetBSD/releases) page.

### Building Xorg

Requires the NetBSD source (`src-netbsd-10.zip`) and X11 source (`xsrc.tgz`) in the
same directory. The build uses a hybrid approach: pre-built binary sets for libraries
and a cross-compiled Xorg server.

```bash
./xorg/build-xorg.sh /path/to/src-netbsd-10.zip
```

Output: `xorg/output/xserver-wsfb-mvme68k.tgz`

### Installing on guest

1. Transfer the Xorg server package to the guest via CD-ROM
   - Local build: `xserver-wsfb-mvme68k.tgz`
   - Releases download: `xserver-wsfb-mvme68k-<hash>.tgz` (filename includes commit hash)
2. Install X11 base sets (xbase, xcomp, xetc, xfont, xserver) from the NetBSD release
3. Extract the Xorg server: `cd / && tar xpzf /mnt/xserver-wsfb-mvme68k*.tgz`
4. Create symlink: `ln -s /usr/X11R7/bin/Xorg /usr/X11R7/bin/X`
5. Create `/etc/X11/xorg.conf` (see emulator docs for details)
6. Run `startx`

## Building

### Quick build with Docker (recommended)

Requires Docker and the NetBSD source zip (`src-netbsd-10.zip`).

**Linux / macOS / WSL:**
```bash
./build.sh /path/to/src-netbsd-10.zip
```

**Windows (PowerShell):**
```powershell
.\build.ps1 D:\path\to\src-netbsd-10.zip
```

The kernel image is output to `output/netbsd`.

### Manual build

**Prerequisites:**
- NetBSD source tree (netbsd-10 branch)
- m68k cross-compiler (`m68k--netbsd-gcc`)

### Apply patches

```bash
cd /path/to/netbsd-10/src
for patch in /path/to/Em68030-Guest-NetBSD/patches/*.patch; do
    patch -p1 < "$patch"
done
```

### Copy driver source

```bash
cp /path/to/Em68030-Guest-NetBSD/drivers/em68030fb/em68030fb.c \
   /path/to/Em68030-Guest-NetBSD/drivers/em68030input/em68030kbd.c \
   /path/to/Em68030-Guest-NetBSD/drivers/em68030input/em68030mouse.c \
   /path/to/netbsd-10/src/sys/arch/mvme68k/dev/
```

### Copy kernel config

```bash
cp /path/to/Em68030-Guest-NetBSD/configs/MVME147_FB \
   /path/to/netbsd-10/src/sys/arch/mvme68k/conf/
```

### Build kernel

```bash
cd /path/to/netbsd-10/src
./build.sh -m mvme68k -u tools
./build.sh -m mvme68k -u kernel=MVME147_FB
```

The resulting kernel is at `obj/sys/arch/mvme68k/compile/MVME147_FB/netbsd`.
Load it in the emulator via **File > Open ELF**.

## Related Projects

- [Em68030_WinUI3Cpp](https://github.com/hha0x617/Em68030_WinUI3Cpp) — Emulator (C++/WinUI3)
- [Em68030_CsWPF](https://github.com/hha0x617/Em68030_CsWPF) — Emulator (C#/WPF)
- [Em68030-Guest-Linux](https://github.com/hha0x617/Em68030-Guest-Linux) — Linux guest components

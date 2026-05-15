# Em68030-Guest-NetBSD

[Japanese documentation (README_ja.md)](README_ja.md)

Guest-side NetBSD kernel patches, drivers, and configurations for the
Em68030 MC68030/MVME147 emulator
([Em68030_WinUI3Cpp](https://github.com/hha0x617/Em68030_WinUI3Cpp),
[Em68030_CsWPF](https://github.com/hha0x617/Em68030_CsWPF)).

*The repository-specific assets — the `em68030fb` / `em68030input`
drivers under `drivers/`, the kernel patches under `patches/`, the
kernel configs under `configs/`, the Xorg build glue under `xorg/`,
the Docker / build scripts (`docker/`, `build.sh`, `build.ps1`), and
the GitHub Actions workflows — are authored through vibe coding with
[Claude Code](https://docs.anthropic.com/en/docs/claude-code).
Upstream NetBSD source (kernel and `xsrc`) is **not** AI-generated;
it is fetched verbatim from cdn.netbsd.org at build time.*

## License

This repository is licensed under the 2-clause BSD license. See [LICENSE](LICENSE) for details.

The emulator itself is licensed under Apache License 2.0 in separate repositories
([Em68030_WinUI3Cpp](https://github.com/hha0x617/Em68030_WinUI3Cpp),
[Em68030_CsWPF](https://github.com/hha0x617/Em68030_CsWPF)).

The release artifact `xserver-wsfb-mvme68k-*.tgz` includes Xorg
binaries built from the upstream NetBSD `xsrc` tree.  Those
components retain their original MIT / Xorg license; for the
authoritative license text, see the upstream NetBSD `xsrc`
distribution (under `cdn.netbsd.org/pub/NetBSD/NetBSD-<VER>/source/sets/xsrc.tgz`
— current CI artifacts are built against
[NetBSD 10.1](https://cdn.netbsd.org/pub/NetBSD/NetBSD-10.1/source/sets/xsrc.tgz))
that the build script downloads at build time.  The COPYING /
license files are not currently bundled inside the binary
tarball — adding them is tracked as a follow-up.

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

**MVME147_FB** — Kernel configuration based on GENERIC with Em68030-specific additions.

**Key differences from GENERIC:**

| Category | Options | Description |
|----------|---------|-------------|
| Target board | `options MVME147` only | GENERIC includes all mvme68k boards; MVME147_FB targets only MVME147 |
| Framebuffer | `genfb0 at mainbus0` | Em68030 virtual framebuffer via `genfb(4)` |
| Keyboard | `emkbd0 at mainbus0`, `wskbd* at emkbd?` | Em68030 virtual keyboard via `wskbd(4)` |
| Mouse | `emmouse0 at mainbus0`, `wsmouse* at emmouse?` | Em68030 virtual mouse via `wsmouse(4)` |
| wscons | `wsdisplay* at genfb?`, `pseudo-device wsmux` | Framebuffer console and input multiplexer |
| wscons options | `WSEMUL_VT100`, `WSDISPLAY_COMPAT_USL`, `PCKBD_LAYOUT="KB_US"` | VT100 emulation, VT handling, US keyboard layout |
| wscons colors | `WS_DEFAULT_FG=WHITE`, `WS_DEFAULT_BG=BLACK`, `WS_KERNEL_FG=GREEN` | Console color scheme |
| File systems | `PROCFS`, `TMPFS`, `PTYFS`, `CD9660`, `KERNFS`, `MFS`, `NFS` | GENERIC has these plus others; MVME147_FB includes the most commonly needed set |

**Options retained from GENERIC:**
- `FPSP` — MC68040/68881 floating point support
- `INET`, `INET6` — IPv4/IPv6 networking
- `WAPBL` — Write-ahead physical block logging (journaling for FFS)
- `COMPAT_AOUT_M68K` + `compat_netbsd09.config` — Binary compatibility
- SCSI subsystem (`wdsc0`, `sd*`, `cd*`) — MVME147 WD33C93 SCSI controller
- Network (`le0 at pcc?`) — MVME147 AMD LANCE Ethernet
- Serial (`zsc*`, `zstty*`) — Z8530 SCC serial console

## Documentation

| Guide | Description |
|-------|-------------|
| [Guest Setup](#guest-setup) | procfs and other one-time guest configuration |
| [Framebuffer Display Setup](docs/setup_framebuffer.md) | Device nodes, framebuffer console, and X Window System setup |
| [フレームバッファディスプレイ セットアップ](docs/setup_framebuffer_ja.md) | 日本語版 |

## Guest Setup

### Enable procfs

The MVME147_FB kernel includes `PROCFS` support. To mount it:

```sh
mkdir -p /proc
mount -t procfs procfs /proc
```

To mount automatically at boot, add to `/etc/fstab`:

```
procfs  /proc  procfs  rw  0  0
```

Some tools (e.g., `top`, `ps aux`, certain pkgsrc packages) require `/proc` to be mounted.

## Supported NetBSD versions

The build infrastructure accepts a `--netbsd-version` flag (or `NETBSD_VERSION`
environment variable) and is exercised against:

- **NetBSD 10.1** — default, validated end-to-end (CI artifacts on the
  [Releases](https://github.com/hha0x617/Em68030-Guest-NetBSD/releases) page).
- **NetBSD 11** — patches apply cleanly to the `netbsd-11` source branch and
  the driver KPIs match.  Stable 11.0 has not been released yet (latest is
  `11.0_RC4`); CI artifacts will be promoted once the final 11.0 source set
  is published on cdn.netbsd.org.  Until then the workflow accepts an explicit
  `netbsd_version: 11.0_RC4` input via `workflow_dispatch`.

The version string `<VER>` below is what appears under
`cdn.netbsd.org/pub/NetBSD/NetBSD-<VER>/` — examples: `10.1`, `11.0`,
`11.0_RC4`.

## Building Xorg

The `xorg/` directory contains build scripts for the Xorg server with `wsfb` driver.
The official NetBSD/mvme68k release does not include Xorg, so it is cross-compiled
with patches to enable the server for this platform.

Pre-built binaries are available on the
[Releases](https://github.com/hha0x617/Em68030-Guest-NetBSD/releases) page.

Requires the NetBSD source (`src-netbsd-<MAJOR>.zip`, where `MAJOR` is `10` or
`11`) and X11 source (`xsrc.tgz`) in the same directory.  The build uses a
hybrid approach: pre-built binary sets for libraries and a cross-compiled Xorg
server.

```bash
./xorg/build-xorg.sh --netbsd-version 10.1 /path/to/src-netbsd-10.zip
./xorg/build-xorg.sh --netbsd-version 11.0_RC4 /path/to/src-netbsd-11.zip
```

Output: `xorg/output/xserver-wsfb-mvme68k.tgz`

## Building

### Quick build with Docker (recommended)

Requires Docker and the NetBSD source zip (`src-netbsd-<MAJOR>.zip`).

**Linux / macOS / WSL:**
```bash
./build.sh --netbsd-version 10.1   /path/to/src-netbsd-10.zip
./build.sh --netbsd-version 11.0_RC4 /path/to/src-netbsd-11.zip
```

**Windows (PowerShell):**
```powershell
.\build.ps1 -NetBSDVersion 10.1     -NetBSDSrcZip D:\path\to\src-netbsd-10.zip
.\build.ps1 -NetBSDVersion 11.0_RC4 -NetBSDSrcZip D:\path\to\src-netbsd-11.zip
```

If `--netbsd-version` / `-NetBSDVersion` is omitted, the scripts default to
`10.1`.  The kernel image is output to `output/netbsd`.

### Manual build

**Prerequisites:**
- NetBSD source tree (`netbsd-10` or `netbsd-11` branch)
- m68k cross-compiler (`m68k--netbsd-gcc`)

### Apply patches

```bash
cd /path/to/netbsd-src   # netbsd-10 or netbsd-11 checkout
for patch in /path/to/Em68030-Guest-NetBSD/patches/*.patch; do
    patch -p1 < "$patch"
done
```

### Copy driver source

```bash
cp /path/to/Em68030-Guest-NetBSD/drivers/em68030fb/em68030fb.c \
   /path/to/Em68030-Guest-NetBSD/drivers/em68030input/em68030kbd.c \
   /path/to/Em68030-Guest-NetBSD/drivers/em68030input/em68030mouse.c \
   /path/to/netbsd-src/sys/arch/mvme68k/dev/
```

### Copy kernel config

```bash
cp /path/to/Em68030-Guest-NetBSD/configs/MVME147_FB \
   /path/to/netbsd-src/sys/arch/mvme68k/conf/
```

### Build kernel

```bash
cd /path/to/netbsd-src
./build.sh -m mvme68k -u tools
./build.sh -m mvme68k -u kernel=MVME147_FB
```

The resulting kernel is at `obj/sys/arch/mvme68k/compile/MVME147_FB/netbsd`.
Load it in the emulator via **File > Open ELF**.

## Related Projects

- [Em68030_WinUI3Cpp](https://github.com/hha0x617/Em68030_WinUI3Cpp) — Emulator (C++/WinUI3)
- [Em68030_CsWPF](https://github.com/hha0x617/Em68030_CsWPF) — Emulator (C#/WPF)
- [Em68030-Guest-Linux](https://github.com/hha0x617/Em68030-Guest-Linux) — Linux guest components

## Acknowledgments

This project depends on the continued effort of the NetBSD community to keep
NetBSD/mvme68k usable on modern systems. We would like to express our sincere
thanks to:

- **The NetBSD Project** — for its long-standing commitment to "Of course it runs
  NetBSD" and for continuing to build, test, and release NetBSD/mvme68k. The kernel
  drivers in this repository (`em68030fb`, `em68030kbd`, `em68030mouse`) are
  implemented against NetBSD's `wsdisplay` / `wsfb` / `wskbd` / `wsmouse` frameworks,
  which are themselves the product of years of collaborative work by the NetBSD
  driver community. See https://www.netbsd.org/ports/mvme68k/

- **The `port-mvme68k` maintainers** — for keeping the mvme68k port functional
  against the moving target of kernel changes, pkgsrc updates, and evolving
  toolchains. Without their work, this emulator's NetBSD guest would not exist.

- **The X.Org Foundation** — for the Xorg server and the wsfb driver. This
  repository provides pre-built Xorg binaries for NetBSD/mvme68k on its Releases
  page, in addition to the configuration files under `xorg/`. Running X Window
  System on an emulated m68k machine is possible only because the Xorg community
  treats unusual architectures and framebuffer devices as supported targets. See
  https://www.x.org/wiki/

Their continuous effort is what makes this project possible.

## Contributing and Policies

- Contribution workflow: [`CONTRIBUTING.md`](CONTRIBUTING.md)
- Code of Conduct: [`CODE_OF_CONDUCT.md`](CODE_OF_CONDUCT.md) (Contributor Covenant 2.1)
- Security: [`SECURITY.md`](SECURITY.md)

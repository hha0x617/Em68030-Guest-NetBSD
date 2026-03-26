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

## Contents

### drivers/em68030fb/

NetBSD kernel driver that reads framebuffer parameters from the EMFB control
registers at `$FFFE8000` and attaches as a `genfb(4)` device for `wscons(4)`.

This enables graphical console output on NetBSD running in the emulator.

### patches/

- **em68030fb-genfb.patch** — Adds `em68030fb` device to the mvme68k kernel:
  - Registers `em68030fb` in `files.mvme68k`
  - Adds the device to the MVME147 mainbus device list

### configs/

- **MVME147_FB** — Kernel configuration with framebuffer support
  (MVME147-only, includes wscons, genfb, VT100 emulation)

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

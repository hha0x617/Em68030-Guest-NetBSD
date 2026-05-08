# Contributing to Em68030-Guest-NetBSD

Thanks for your interest!  This repository builds a NetBSD guest
image for the [em68030](https://github.com/hha0x617/Em68030_CsWPF)
emulator family — wscons-style framebuffer / input drivers, a
small set of patches against the NetBSD source tree, build scripts
that fetch upstream NetBSD source from `cdn.netbsd.org`, and a
secondary track that builds a `wsfb`-targeted Xorg server.

## Build prerequisites

The repo's build is fully containerised; you only need:

- **Docker** (or Docker Desktop on Windows)
- **bash** (Linux/macOS) or **PowerShell** (Windows)

`build.sh` (Linux/macOS) and `build.ps1` (Windows) wrap the kernel
build.  `xorg/build-xorg.sh` / `xorg/build-xorg.ps1` wrap the Xorg
build.  See [`README.md`](README.md) for the full recipes.

The Xorg track downloads `xsrc.tgz` from
[cdn.netbsd.org](https://cdn.netbsd.org/) at build time; this
repository does not redistribute Xorg source.  The release artifact
(`xserver-wsfb-mvme68k-*.tgz`) embeds Xorg's MIT / Xorg license
files alongside the binaries.

## Coding style

* Drivers under `drivers/` follow upstream NetBSD coding conventions
  (KNF — `style(9)`).  Tab indent, K&R braces.
* Patches under `patches/` are produced via `diff -u` against the
  matching NetBSD source revision; keep them minimal and
  rebase-friendly.
* Build scripts (`*.sh`) use POSIX-friendly bash, `set -euo pipefail`.
* PowerShell scripts (`*.ps1`) use `$ErrorActionPreference = 'Stop'`
  and avoid pipeline-state mutation across functions.
* Kernel configs in `configs/` (e.g. `MVME147_FB`) are committed
  verbatim — do not hand-edit values that are normally derived.

## Reporting bugs / requesting features

Use the issue templates in
[`.github/ISSUE_TEMPLATE/`](.github/ISSUE_TEMPLATE/).  Security
vulnerabilities go through [`SECURITY.md`](SECURITY.md) instead.
For upstream NetBSD or Xorg issues unrelated to this repo's
drivers / patches, file them with the respective project — not
here.

## Code of Conduct

This project follows the [Contributor Covenant 2.1](CODE_OF_CONDUCT.md).
By participating you are expected to uphold those standards.
Reports of unacceptable behaviour go to the contact address listed
in the Code of Conduct.

## License

By submitting a contribution you agree it will be licensed under
the same **2-clause BSD** terms as the rest of the repository.
This matches NetBSD upstream's licensing convention.

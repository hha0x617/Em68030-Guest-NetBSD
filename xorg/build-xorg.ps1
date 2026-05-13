# Build Xorg server with wsfb driver for NetBSD/mvme68k.
#
# Builds only the Xorg server, wsfb video driver, and input drivers.
#
# -NetBSDVersion defaults to $env:NETBSD_VERSION or "10.1".  Examples:
# "10.1", "11.0", "11.0_RC4".  Used for diagnostic messages and default
# search paths; actual source comes from the user-provided zip.
#
# Required files (in the same directory as src-netbsd-${MAJOR}.zip):
#   src-netbsd-${MAJOR}.zip  - NetBSD base/kernel source
#   xsrc.tgz                 - NetBSD X11 source
#     Download from: https://cdn.netbsd.org/pub/NetBSD/NetBSD-<VER>/source/sets/xsrc.tgz
#
# Usage:
#   .\build-xorg.ps1 [-NetBSDVersion <ver>] [-SourceZip <path>]

param(
    [string]$SourceZip,
    [string]$NetBSDVersion
)

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$ProjectDir = Split-Path -Parent $ScriptDir

if (-not $NetBSDVersion) {
    $NetBSDVersion = if ($env:NETBSD_VERSION) { $env:NETBSD_VERSION } else { "10.1" }
}
$NetBSDMajor = ($NetBSDVersion -split '\.')[0]

if (-not $SourceZip) {
    $candidates = @(
        (Join-Path $ProjectDir "..\em68030\NetBSD\src-netbsd-${NetBSDMajor}.zip"),
        (Join-Path $ProjectDir "src-netbsd-${NetBSDMajor}.zip"),
        (Join-Path $ProjectDir "..\em68030\NetBSD\src-netbsd-10.zip"),
        (Join-Path $ProjectDir "src-netbsd-10.zip")
    )
    foreach ($c in $candidates) {
        if (Test-Path $c) { $SourceZip = (Resolve-Path $c).Path; break }
    }
}

if (-not $SourceZip -or -not (Test-Path $SourceZip)) {
    Write-Error "Usage: .\build-xorg.ps1 [-NetBSDVersion <ver>] [-SourceZip <path>]"
    exit 1
}
$SourceZip = (Resolve-Path $SourceZip).Path
$SrcDir = Split-Path $SourceZip

# Find xsrc.tgz in the same directory
$XsrcTgz = $null
foreach ($name in @("xsrc.tgz", "xsrc.tar.xz", "xsrc.tar.gz")) {
    $candidate = Join-Path $SrcDir $name
    if (Test-Path $candidate) { $XsrcTgz = (Resolve-Path $candidate).Path; break }
}

if (-not $XsrcTgz) {
    Write-Error @"
xsrc.tgz not found in $SrcDir
Download from: https://cdn.netbsd.org/pub/NetBSD/NetBSD-${NetBSDVersion}/source/sets/xsrc.tgz
"@
    exit 1
}

Write-Host "=== Em68030 Xorg Server Builder ==="
Write-Host "NetBSD: $NetBSDVersion"
Write-Host "Source: $SourceZip"
Write-Host "X11:    $XsrcTgz"
Write-Host ""

$DockerImage = "em68030-xorg-builder"
$DockerDir = Join-Path $ScriptDir "docker"
if (-not (Test-Path $DockerDir)) { New-Item -ItemType Directory -Path $DockerDir | Out-Null }
@"
FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y build-essential curl unzip zlib1g-dev && rm -rf /var/lib/apt/lists/*
WORKDIR /build
"@ | Set-Content -Path (Join-Path $DockerDir "Dockerfile") -Encoding UTF8

Write-Host "Building Docker image..."
docker build -t $DockerImage $DockerDir 2>&1 | Out-Null

$OutputDir = Join-Path $ScriptDir "output"
if (-not (Test-Path $OutputDir)) { New-Item -ItemType Directory -Path $OutputDir | Out-Null }

Write-Host "Starting build..."
docker run --rm `
    -v "${SourceZip}:/build/src-netbsd.zip:ro" `
    -v "${XsrcTgz}:/build/xsrc.tgz:ro" `
    -v "${OutputDir}:/build/output" `
    -e "NETBSD_VERSION=$NetBSDVersion" `
    $DockerImage `
    bash -c @'
set -euo pipefail
NPROC=$(nproc)

echo "=== [1/5] Extracting base source (${NETBSD_VERSION}) ==="
cd /build
unzip -q src-netbsd.zip -d src-extract
SRCDIR=$(realpath $(find src-extract -maxdepth 2 -name "build.sh" -printf "%h" | head -1))

echo "=== [2/5] Extracting X11 source ==="
# xsrc.tgz extracts to usr/xsrc/; build.sh expects xsrc/ as sibling of SRCDIR
cd "$(dirname "$SRCDIR")"
tar xf /build/xsrc.tgz --strip-components=1 2>/dev/null || tar xzf /build/xsrc.tgz --strip-components=1
cd "$SRCDIR"
ls -d ../xsrc/external/mit/xorg-server 2>/dev/null && echo "  Xorg server source: found" || { echo "  ERROR: Xorg server source not found"; exit 1; }

echo "=== [3/5] Patching for mvme68k Xorg support ==="
awk '/${MACHINE} == "mac68k"/ && !done { print; print "    ${MACHINE} == \"mvme68k\"\t|| \\\\"; done=1; next } 1' \
    share/mk/bsd.own.mk > share/mk/bsd.own.mk.tmp && mv share/mk/bsd.own.mk.tmp share/mk/bsd.own.mk

# Must be BEFORE bsd.subdir.mk include
awk 'index($0,"bsd.subdir.mk") { print ".if ${MACHINE} == \"mvme68k\""; print "SUBDIR+=\txf86-video-wsfb"; print ".endif"; print "" } 1' \
    external/mit/xorg/server/drivers/Makefile > /tmp/drivers.tmp && \
    mv /tmp/drivers.tmp external/mit/xorg/server/drivers/Makefile

# Patch 3: Disable DRI/DRI2 for mvme68k (no GPU)
sed -i 's/dri dri2 //' external/mit/xorg/server/xorg-server/hw/xfree86/Makefile

# Patch 4: Remove GPU dependencies from Xorg link Makefile
XORG_MK=external/mit/xorg/server/xorg-server/hw/xfree86/Xorg/Makefile
sed -i '/LDADD.*dri/d; /LDADD.*glx/d; /LDADD.*GL/d; /LDADD.*drm/d; /LDADD.*pciaccess/d; /LDADD.*glamor/d; /LDADD.*epoxy/d; /LDADD.*Xv/d; /DPADD.*dri/d; /DPADD.*glx/d; /DPADD.*GL/d; /DPADD.*PCIACCESS/d; /DPADD.*XSHMFENCE/d; /DPADD.*XV/d' "$XORG_MK"

echo "=== [4/5] Building cross-tools (with X11) ==="
./build.sh -m mvme68k -x -u -j$NPROC tools 2>&1 | tail -3

echo "=== [5/5] Building distribution (with Xorg) ==="
echo "  This will take a long time..."
./build.sh -m mvme68k -x -u -j$NPROC distribution 2>&1 | tail -5

DESTDIR=$(realpath obj/destdir.mvme68k)

echo "=== Packaging ==="
cd "$DESTDIR"
FILES=""
[ -f ./usr/X11R7/bin/Xorg ] && FILES="$FILES ./usr/X11R7/bin/Xorg"
[ -d ./usr/X11R7/lib/modules ] && FILES="$FILES ./usr/X11R7/lib/modules"

if [ -z "$FILES" ]; then
    echo "ERROR: Xorg binary not found"
    ls -laR usr/X11R7/ 2>/dev/null | head -30
    exit 1
fi

tar czf /build/output/xserver-wsfb-mvme68k.tgz $FILES
tar tzf /build/output/xserver-wsfb-mvme68k.tgz
ls -lh /build/output/xserver-wsfb-mvme68k.tgz
echo "=== Build complete ==="
'@

if ($LASTEXITCODE -ne 0) {
    Write-Error "Build failed"
    exit 1
}

Write-Host ""
Write-Host "=== Done ==="
Write-Host "Output: $OutputDir"
Get-ChildItem $OutputDir

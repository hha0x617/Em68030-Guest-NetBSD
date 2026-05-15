# Build NetBSD MVME147 kernel with em68030fb framebuffer support using Docker.
#
# Usage:
#   .\build.ps1 [-NetBSDVersion <ver>] [-NetBSDSrcZip <path>]
#   .\build.ps1 [<path-to-netbsd-src.zip>]            # positional, back-compat
#
# -NetBSDVersion defaults to $env:NETBSD_VERSION or "10.1".  The version
# string is what appears under cdn.netbsd.org/pub/NetBSD/NetBSD-<VER>/ —
# examples: "10.1", "11.0", "11.0_RC4".  It is currently used only for
# diagnostic messages and default search paths; the actual source comes
# from the user-provided zip.
#
# Output:
#   output\netbsd   - kernel image (load via File > Open ELF in the emulator)

param(
    [string]$NetBSDSrcZip,
    [string]$NetBSDVersion
)

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$DockerImage = "em68030-netbsd-builder"
$KernelConfig = "MVME147_FB"
$OutputDir = Join-Path $ScriptDir "output"

if (-not $NetBSDVersion) {
    $NetBSDVersion = if ($env:NETBSD_VERSION) { $env:NETBSD_VERSION } else { "10.1" }
}
# Derive major (10, 11, ...) for default search paths.
$NetBSDMajor = ($NetBSDVersion -split '\.')[0]

# Find NetBSD source zip
if (-not $NetBSDSrcZip) {
    $candidates = @(
        (Join-Path $ScriptDir "..\em68030\NetBSD\src-netbsd-${NetBSDMajor}.zip"),
        (Join-Path $ScriptDir "src-netbsd-${NetBSDMajor}.zip"),
        (Join-Path $ScriptDir "..\em68030\NetBSD\src-netbsd-10.zip"),
        (Join-Path $ScriptDir "src-netbsd-10.zip")
    )
    foreach ($c in $candidates) {
        if (Test-Path $c) {
            $NetBSDSrcZip = (Resolve-Path $c).Path
            break
        }
    }
}

if (-not $NetBSDSrcZip -or -not (Test-Path $NetBSDSrcZip)) {
    Write-Error @"
NetBSD source zip not found.
Usage: .\build.ps1 [-NetBSDVersion <ver>] [-NetBSDSrcZip <path>]

Download source from: https://cdn.netbsd.org/pub/NetBSD/NetBSD-${NetBSDVersion}/source/sets/
"@
    exit 1
}

Write-Host "=== Em68030 NetBSD Kernel Builder ==="
Write-Host "NetBSD: $NetBSDVersion"
Write-Host "Source: $NetBSDSrcZip"
Write-Host "Config: $KernelConfig"
Write-Host ""

# Build Docker image
Write-Host "--- Building Docker image ---"
docker build -t $DockerImage (Join-Path $ScriptDir "docker")

# Create output directory
New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null

$PatchesDir = Join-Path $ScriptDir "patches"
$DriversDir = Join-Path $ScriptDir "drivers"
$ConfigsDir = Join-Path $ScriptDir "configs"

Write-Host "--- Starting kernel build ---"
docker run --rm `
    -v "${NetBSDSrcZip}:/build/src-netbsd.zip:ro" `
    -v "${PatchesDir}:/build/patches:ro" `
    -v "${DriversDir}:/build/drivers:ro" `
    -v "${ConfigsDir}:/build/configs:ro" `
    -v "${OutputDir}:/build/output" `
    -e "NETBSD_VERSION=$NetBSDVersion" `
    $DockerImage `
    bash -c @'
set -euo pipefail

echo "--- Extracting NetBSD source (${NETBSD_VERSION}) ---"
cd /build
unzip -q src-netbsd.zip -d src-extract
SRCDIR=$(find src-extract -maxdepth 1 -name "build.sh" -printf "%h" 2>/dev/null || true)
if [ -z "$SRCDIR" ]; then
    SRCDIR=$(find src-extract -maxdepth 2 -name "build.sh" -printf "%h" | head -1)
fi
echo "Source dir: $SRCDIR"

echo "--- Applying patches ---"
cd "$SRCDIR"
NETBSD_MAJOR="${NETBSD_VERSION%%.*}"
for patch in /build/patches/*.patch; do
    [ -e "$patch" ] || continue
    echo "Applying $(basename $patch)..."
    patch -p1 -N < "$patch" || true
done
VER_DIR="/build/patches/netbsd-${NETBSD_MAJOR}"
if [ -d "$VER_DIR" ]; then
    for patch in "$VER_DIR"/*.patch; do
        [ -e "$patch" ] || continue
        echo "Applying netbsd-${NETBSD_MAJOR}/$(basename $patch)..."
        patch -p1 -N < "$patch" || true
    done
fi

echo "--- Copying driver source ---"
cp /build/drivers/em68030fb/em68030fb.c sys/arch/mvme68k/dev/
cp /build/drivers/em68030input/em68030kbd.c sys/arch/mvme68k/dev/
cp /build/drivers/em68030input/em68030mouse.c sys/arch/mvme68k/dev/

echo "--- Copying kernel config ---"
cp /build/configs/MVME147_FB sys/arch/mvme68k/conf/

echo "--- Building cross-tools ---"
./build.sh -m mvme68k -u -j$(nproc) tools

echo "--- Building kernel ---"
./build.sh -m mvme68k -u -j$(nproc) kernel=MVME147_FB

echo "--- Copying output ---"
NETBSD_BIN=$(find . -name "netbsd" -path "*MVME147_FB*" | head -1)
if [ -n "$NETBSD_BIN" ]; then
    cp "$NETBSD_BIN" /build/output/netbsd
    ls -la /build/output/netbsd
    echo "=== Build successful ==="
else
    echo "=== Build failed: netbsd binary not found ==="
    exit 1
fi
'@

if ($LASTEXITCODE -ne 0) {
    Write-Error "Build failed"
    exit 1
}

Write-Host ""
Write-Host "Kernel image: $OutputDir\netbsd"
Write-Host "Load in emulator via: File > Open ELF"

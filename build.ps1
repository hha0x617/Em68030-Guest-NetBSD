# Build NetBSD MVME147 kernel with em68030fb framebuffer support using Docker.
#
# Usage:
#   .\build.ps1 [path-to-src-netbsd-10.zip]
#
# Output:
#   output\netbsd   - kernel image (load via File > Open ELF in the emulator)

param(
    [string]$NetBSDSrcZip
)

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$DockerImage = "em68030-netbsd-builder"
$KernelConfig = "MVME147_FB"
$OutputDir = Join-Path $ScriptDir "output"

# Find NetBSD source zip
if (-not $NetBSDSrcZip) {
    $candidates = @(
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
Usage: .\build.ps1 [path-to-src-netbsd-10.zip]

Download from: https://cdn.netbsd.org/pub/NetBSD/NetBSD-10.1/source/sets/
"@
    exit 1
}

Write-Host "=== Em68030 NetBSD Kernel Builder ==="
Write-Host "Source: $NetBSDSrcZip"
Write-Host "Config: $KernelConfig"
Write-Host ""

# Build Docker image
Write-Host "--- Building Docker image ---"
docker build -t $DockerImage (Join-Path $ScriptDir "docker")

# Create output directory
New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null

# Convert Windows paths to Docker-compatible paths
$SrcZipMount = $NetBSDSrcZip -replace '\\', '/' -replace '^([A-Z]):', { "/$($_.Groups[1].Value.ToLower())" }
$PatchesMount = (Join-Path $ScriptDir "patches") -replace '\\', '/' -replace '^([A-Z]):', { "/$($_.Groups[1].Value.ToLower())" }
$DriversMount = (Join-Path $ScriptDir "drivers") -replace '\\', '/' -replace '^([A-Z]):', { "/$($_.Groups[1].Value.ToLower())" }
$ConfigsMount = (Join-Path $ScriptDir "configs") -replace '\\', '/' -replace '^([A-Z]):', { "/$($_.Groups[1].Value.ToLower())" }
$OutputMount = $OutputDir -replace '\\', '/' -replace '^([A-Z]):', { "/$($_.Groups[1].Value.ToLower())" }

Write-Host "--- Starting kernel build ---"
docker run --rm `
    -v "${SrcZipMount}:/build/src-netbsd-10.zip:ro" `
    -v "${PatchesMount}:/build/patches:ro" `
    -v "${DriversMount}:/build/drivers:ro" `
    -v "${ConfigsMount}:/build/configs:ro" `
    -v "${OutputMount}:/build/output" `
    $DockerImage `
    bash -c @'
set -euo pipefail

echo "--- Extracting NetBSD source ---"
cd /build
unzip -q src-netbsd-10.zip -d src-extract
if [ -d src-extract/netbsd-10 ]; then
    SRCDIR=/build/src-extract/netbsd-10
elif [ -d src-extract/src ]; then
    SRCDIR=/build/src-extract/src
else
    SRCDIR=/build/src-extract
fi

echo "--- Applying patches ---"
cd "$SRCDIR"
for patch in /build/patches/*.patch; do
    echo "Applying $(basename $patch)..."
    patch -p1 -N < "$patch" || true
done

echo "--- Copying driver source ---"
cp /build/drivers/em68030fb/em68030fb.c sys/arch/mvme68k/dev/

echo "--- Copying kernel config ---"
cp /build/configs/MVME147_FB sys/arch/mvme68k/conf/

echo "--- Building cross-tools ---"
./build.sh -m mvme68k -u -j$(nproc) tools 2>&1 | tail -5

echo "--- Building kernel ---"
./build.sh -m mvme68k -u -j$(nproc) kernel=MVME147_FB 2>&1 | tail -20

echo "--- Copying output ---"
NETBSD_BIN=$(find obj -name "netbsd" -path "*/compile/MVME147_FB/*" | head -1)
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

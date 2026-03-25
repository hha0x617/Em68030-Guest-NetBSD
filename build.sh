#!/bin/bash
# Build NetBSD MVME147 kernel with em68030fb framebuffer support using Docker.
#
# Usage:
#   ./build.sh [path-to-netbsd-src.zip]
#
# If no argument is given, the script looks for src-netbsd-10.zip in common locations.
#
# Output:
#   output/netbsd   - kernel image (load via File > Open ELF in the emulator)

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
DOCKER_IMAGE="em68030-netbsd-builder"
KERNEL_CONFIG="MVME147_FB"
OUTPUT_DIR="${SCRIPT_DIR}/output"

# Find NetBSD source zip
if [ $# -ge 1 ]; then
    NETBSD_SRC_ZIP="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
else
    # Search common locations
    for candidate in \
        "${SCRIPT_DIR}/../em68030/NetBSD/src-netbsd-10.zip" \
        "${SCRIPT_DIR}/src-netbsd-10.zip" \
        "$HOME/src-netbsd-10.zip"; do
        if [ -f "$candidate" ]; then
            NETBSD_SRC_ZIP="$(cd "$(dirname "$candidate")" && pwd)/$(basename "$candidate")"
            break
        fi
    done
fi

if [ -z "${NETBSD_SRC_ZIP:-}" ] || [ ! -f "$NETBSD_SRC_ZIP" ]; then
    echo "Error: NetBSD source zip not found."
    echo "Usage: $0 [path-to-src-netbsd-10.zip]"
    echo ""
    echo "Download from: https://cdn.netbsd.org/pub/NetBSD/NetBSD-10.1/source/sets/"
    echo "  (you need src.tgz and syssrc.tgz, or a combined zip)"
    exit 1
fi

echo "=== Em68030 NetBSD Kernel Builder ==="
echo "Source: ${NETBSD_SRC_ZIP}"
echo "Config: ${KERNEL_CONFIG}"
echo ""

# Build Docker image
echo "--- Building Docker image ---"
docker build -t "${DOCKER_IMAGE}" "${SCRIPT_DIR}/docker"

# Create output directory
mkdir -p "${OUTPUT_DIR}"

# Run build in Docker
echo "--- Starting kernel build ---"
docker run --rm \
    -v "${NETBSD_SRC_ZIP}:/build/src-netbsd-10.zip:ro" \
    -v "${SCRIPT_DIR}/patches:/build/patches:ro" \
    -v "${SCRIPT_DIR}/drivers:/build/drivers:ro" \
    -v "${SCRIPT_DIR}/configs:/build/configs:ro" \
    -v "${OUTPUT_DIR}:/build/output" \
    "${DOCKER_IMAGE}" \
    bash -c '
set -euo pipefail

echo "--- Extracting NetBSD source ---"
cd /build
unzip -q src-netbsd-10.zip -d src-extract
# Handle both zip structures: netbsd-10/... or src/...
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
'

echo ""
echo "Kernel image: ${OUTPUT_DIR}/netbsd"
echo "Load in emulator via: File > Open ELF"

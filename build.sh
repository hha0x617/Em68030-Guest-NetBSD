#!/bin/bash
# Build NetBSD MVME147 kernel with em68030fb framebuffer support using Docker.
#
# Usage:
#   ./build.sh [--netbsd-version VER] [path-to-netbsd-src.zip]
#
# If --netbsd-version is omitted, NETBSD_VERSION env is used; otherwise it
# defaults to "10.1".  The version string is what appears under
# cdn.netbsd.org/pub/NetBSD/NetBSD-<VER>/ — concrete examples are "10.1",
# "11.0", and "11.0_RC4".  It is currently used only for diagnostic messages
# and default search paths; the actual source comes from the user-provided
# zip.
#
# If no zip is given, the script looks for src-netbsd-${MAJOR}.zip
# (MAJOR = "10" or "11") in common locations.
#
# Output:
#   output/netbsd   - kernel image (load via File > Open ELF in the emulator)

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
DOCKER_IMAGE="em68030-netbsd-builder"
KERNEL_CONFIG="MVME147_FB"
OUTPUT_DIR="${SCRIPT_DIR}/output"

# Parse args
NETBSD_VERSION="${NETBSD_VERSION:-10.1}"
NETBSD_SRC_ARG=""
while [ $# -gt 0 ]; do
    case "$1" in
        --netbsd-version)
            NETBSD_VERSION="$2"
            shift 2
            ;;
        --netbsd-version=*)
            NETBSD_VERSION="${1#--netbsd-version=}"
            shift
            ;;
        -h|--help)
            echo "Usage: $0 [--netbsd-version VER] [path-to-netbsd-src.zip]"
            echo ""
            echo "  --netbsd-version VER   NetBSD version label (default: 10.1)."
            echo "                         Examples: 10.1, 11.0, 11.0_RC4."
            echo "  path-to-netbsd-src.zip Source zip (default: search common locations)."
            exit 0
            ;;
        *)
            NETBSD_SRC_ARG="$1"
            shift
            ;;
    esac
done

# Derive the major (10, 11, ...) from the version for default search paths.
NETBSD_MAJOR="${NETBSD_VERSION%%.*}"

# Find NetBSD source zip
if [ -n "$NETBSD_SRC_ARG" ]; then
    NETBSD_SRC_ZIP="$(cd "$(dirname "$NETBSD_SRC_ARG")" && pwd)/$(basename "$NETBSD_SRC_ARG")"
else
    # Search common locations.  Versioned names tried first so that a coexisting
    # 10-era and 11-era checkout in the same workspace resolve to the right one.
    for candidate in \
        "${SCRIPT_DIR}/../em68030/NetBSD/src-netbsd-${NETBSD_MAJOR}.zip" \
        "${SCRIPT_DIR}/src-netbsd-${NETBSD_MAJOR}.zip" \
        "$HOME/src-netbsd-${NETBSD_MAJOR}.zip" \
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
    echo "Usage: $0 [--netbsd-version VER] [path-to-netbsd-src.zip]"
    echo ""
    echo "Download source from: https://cdn.netbsd.org/pub/NetBSD/NetBSD-${NETBSD_VERSION}/source/sets/"
    echo "  (you need src.tgz and syssrc.tgz, or a combined zip)"
    exit 1
fi

echo "=== Em68030 NetBSD Kernel Builder ==="
echo "NetBSD: ${NETBSD_VERSION}"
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
    -v "${NETBSD_SRC_ZIP}:/build/src-netbsd.zip:ro" \
    -v "${SCRIPT_DIR}/patches:/build/patches:ro" \
    -v "${SCRIPT_DIR}/drivers:/build/drivers:ro" \
    -v "${SCRIPT_DIR}/configs:/build/configs:ro" \
    -v "${OUTPUT_DIR}:/build/output" \
    -e NETBSD_VERSION="${NETBSD_VERSION}" \
    "${DOCKER_IMAGE}" \
    bash -c '
set -euo pipefail

echo "--- Extracting NetBSD source (${NETBSD_VERSION}) ---"
cd /build
unzip -q src-netbsd.zip -d src-extract
SRCDIR=$(find src-extract -maxdepth 2 -name "build.sh" -printf "%h" | head -1)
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
./build.sh -m mvme68k -u -j$(nproc) tools 2>&1 | tail -5

echo "--- Building kernel ---"
./build.sh -m mvme68k -u -j$(nproc) kernel=MVME147_FB 2>&1 | tail -20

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
'

echo ""
echo "Kernel image: ${OUTPUT_DIR}/netbsd"
echo "Load in emulator via: File > Open ELF"

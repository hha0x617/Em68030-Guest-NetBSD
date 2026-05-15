#!/bin/bash
# Build Xorg server with wsfb driver for NetBSD/mvme68k.
#
# Builds only the Xorg server, wsfb video driver, and input drivers
# (not the full X11 distribution). Much faster than a full sets build.
#
# Usage:
#   ./build-xorg.sh [--netbsd-version VER] [path-to-netbsd-src.zip]
#
# --netbsd-version defaults to $NETBSD_VERSION or "10.1".  Examples:
# "10.1", "11.0", "11.0_RC4".  Used for diagnostic messages and default
# search paths; actual source comes from the user-provided zip.
#
# Required files (in the same directory as src-netbsd-${MAJOR}.zip):
#   src-netbsd-${MAJOR}.zip  - NetBSD base/kernel source
#   xsrc.tgz                 - NetBSD X11 source
#     Download from: https://cdn.netbsd.org/pub/NetBSD/NetBSD-<VER>/source/sets/xsrc.tgz
#
# Output:
#   output/xserver-wsfb-mvme68k.tgz  - Xorg server + drivers for installation
#
# Requires Docker.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
DOCKER_IMAGE="em68030-xorg-builder"

NETBSD_VERSION="${NETBSD_VERSION:-10.1}"
SRC_ZIP_ARG=""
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
            exit 0
            ;;
        *)
            SRC_ZIP_ARG="$1"
            shift
            ;;
    esac
done

NETBSD_MAJOR="${NETBSD_VERSION%%.*}"

# Find NetBSD source
SRC_ZIP=""
if [ -n "$SRC_ZIP_ARG" ]; then
    SRC_ZIP="$(cd "$(dirname "$SRC_ZIP_ARG")" && pwd)/$(basename "$SRC_ZIP_ARG")"
else
    for candidate in \
        "$PROJECT_DIR/../em68030/NetBSD/src-netbsd-${NETBSD_MAJOR}.zip" \
        "$SCRIPT_DIR/../src-netbsd-${NETBSD_MAJOR}.zip" \
        "$PROJECT_DIR/../em68030/NetBSD/src-netbsd-10.zip" \
        "$SCRIPT_DIR/../src-netbsd-10.zip"; do
        if [ -f "$candidate" ]; then
            SRC_ZIP="$(cd "$(dirname "$candidate")" && pwd)/$(basename "$candidate")"
            break
        fi
    done
fi

[ -n "$SRC_ZIP" ] && [ -f "$SRC_ZIP" ] || {
    echo "Usage: $0 [--netbsd-version VER] [path-to-netbsd-src.zip]"
    exit 1
}

# Find xsrc.tgz in the same directory as the base source zip
SRC_DIR="$(dirname "$SRC_ZIP")"
XSRC_TGZ=""
for candidate in "$SRC_DIR/xsrc.tgz" "$SRC_DIR/xsrc.tar.xz" "$SRC_DIR/xsrc.tar.gz"; do
    if [ -f "$candidate" ]; then
        XSRC_TGZ="$(cd "$(dirname "$candidate")" && pwd)/$(basename "$candidate")"
        break
    fi
done

[ -n "$XSRC_TGZ" ] || {
    echo "Error: xsrc.tgz not found in $(dirname "$SRC_ZIP")"
    echo "Download from: https://cdn.netbsd.org/pub/NetBSD/NetBSD-${NETBSD_VERSION}/source/sets/xsrc.tgz"
    exit 1
}

echo "=== Em68030 Xorg Server Builder ==="
echo "NetBSD: $NETBSD_VERSION"
echo "Source: $SRC_ZIP"
echo "X11:    $XSRC_TGZ"
echo ""

# Build Docker image
mkdir -p "$SCRIPT_DIR/docker"
cat > "$SCRIPT_DIR/docker/Dockerfile" << 'EOF'
FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y \
    build-essential curl unzip zlib1g-dev \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /build
EOF
docker build -t "$DOCKER_IMAGE" "$SCRIPT_DIR/docker"

mkdir -p "$SCRIPT_DIR/output"

echo "Starting build..."
docker run --rm \
    -v "$SRC_ZIP:/build/src-netbsd.zip:ro" \
    -v "$XSRC_TGZ:/build/xsrc.tgz:ro" \
    -v "$SCRIPT_DIR/output:/build/output" \
    -e NETBSD_VERSION="${NETBSD_VERSION}" \
    "$DOCKER_IMAGE" \
    bash -c '
set -euo pipefail
NPROC=$(nproc)

echo "=== [1/5] Extracting base source (${NETBSD_VERSION}) ==="
cd /build
unzip -q src-netbsd.zip -d src-extract
SRCDIR=$(realpath $(find src-extract -maxdepth 2 -name "build.sh" -printf "%h" | head -1))

echo "=== [2/5] Extracting X11 source ==="
# xsrc.tgz extracts to usr/xsrc/; build.sh expects xsrc/ as sibling of SRCDIR
cd "$(dirname "$SRCDIR")"
tar xf /build/xsrc.tgz --strip-components=1 2>/dev/null || \
tar xzf /build/xsrc.tgz --strip-components=1
cd "$SRCDIR"
ls -d ../xsrc/external/mit/xorg-server 2>/dev/null && echo "  Xorg server source: found" || { echo "  ERROR: Xorg server source not found"; exit 1; }

echo "=== [3/5] Patching for mvme68k Xorg support ==="

# Patch 1: Enable MKXORG_SERVER for mvme68k (add line after mac68k)
awk '/${MACHINE} == "mac68k"/ && !done { print; print "    ${MACHINE} == \"mvme68k\"\t|| \\\\"; done=1; next } 1' \
    share/mk/bsd.own.mk > share/mk/bsd.own.mk.tmp && mv share/mk/bsd.own.mk.tmp share/mk/bsd.own.mk

# Patch 2: Add mvme68k video driver (wsfb) - must be BEFORE bsd.subdir.mk include
awk '"'"'index($0,"bsd.subdir.mk") { print ".if ${MACHINE} == \"mvme68k\""; print "SUBDIR+=\txf86-video-wsfb"; print ".endif"; print "" } 1'"'"' \
    external/mit/xorg/server/drivers/Makefile > /tmp/drivers.tmp && \
    mv /tmp/drivers.tmp external/mit/xorg/server/drivers/Makefile

# Patch 3: Disable DRI/DRI2 for mvme68k (no GPU)
sed -i '"'"'s/dri dri2 //'"'"' external/mit/xorg/server/xorg-server/hw/xfree86/Makefile

# Patch 4: Remove GPU dependencies from Xorg link Makefile
XORG_MK=external/mit/xorg/server/xorg-server/hw/xfree86/Xorg/Makefile
sed -i '"'"'/LDADD.*dri/d; /LDADD.*glx/d; /LDADD.*GL/d; /LDADD.*drm/d; /LDADD.*pciaccess/d; /LDADD.*glamor/d; /LDADD.*epoxy/d; /LDADD.*Xv/d; /DPADD.*dri/d; /DPADD.*glx/d; /DPADD.*GL/d; /DPADD.*PCIACCESS/d; /DPADD.*XSHMFENCE/d; /DPADD.*XV/d'"'"' "$XORG_MK"

# Patch 3: Add mvme68k to xorgos platform list (same as mac68k/luna68k)
XORGOS_MK=external/mit/xorg/server/xorg-server/hw/xfree86/xorgos/Makefile
awk '"'"'index($0,"luna68k") && !done { print; print "    ${MACHINE} == \"mvme68k\" || \\"; done=1; next } 1'"'"' \
    "$XORGOS_MK" > /tmp/xorgos.tmp && mv /tmp/xorgos.tmp "$XORGOS_MK"

grep -c mvme68k share/mk/bsd.own.mk > /dev/null && echo "  bsd.own.mk patched"
grep -c mvme68k external/mit/xorg/server/drivers/Makefile > /dev/null && echo "  drivers/Makefile patched"
grep -c mvme68k external/mit/xorg/server/xorg-server/hw/xfree86/xorgos/Makefile > /dev/null && echo "  xorgos/Makefile patched"
grep -v "dri" external/mit/xorg/server/xorg-server/hw/xfree86/Makefile | grep -q "SUBDIR" && echo "  DRI removed from xfree86/Makefile"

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
    echo "ERROR: Xorg binary not found in destdir"
    echo "Contents of usr/X11R7/bin/:"
    ls -la usr/X11R7/bin/ 2>/dev/null || echo "  (empty)"
    echo "Contents of usr/X11R7/lib/:"
    find usr/X11R7/lib -name "*.so*" 2>/dev/null | head -20 || echo "  (empty)"
    exit 1
fi

tar czf /build/output/xserver-wsfb-mvme68k.tgz $FILES
echo "=== Contents ==="
tar tzf /build/output/xserver-wsfb-mvme68k.tgz
ls -lh /build/output/xserver-wsfb-mvme68k.tgz
echo "=== Build complete ==="
'

echo ""
echo "=== Done ==="
echo "Output: $SCRIPT_DIR/output/"
ls -lh "$SCRIPT_DIR/output/"

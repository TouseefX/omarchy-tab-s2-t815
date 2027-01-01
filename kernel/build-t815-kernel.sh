#!/usr/bin/env bash
# build-t815-kernel.sh — build the arm64 Linux 6.12 kernel for the
# Samsung Galaxy Tab S2 9.7 LTE (SM-T815N0 / gts210ltexx, Exynos 5433)
# from the 20 patches in kernel/patches/t815-arm64/.
#
# Usage:
#   bash kernel/build-t815-kernel.sh [--clean] [-j N] [--out DIR]
#
# Prerequisites:
#   - aarch64-linux-gnu- cross-compiler (gcc-aarch64-linux-gnu)
#   - bc, flex, bison, libssl-dev, device-tree-compiler (dtc)
#   - The 32-bit board DTS (exynos5433-gts210ltexx.dts) must be created
#     in the kernel tree first (see PORTING-GUIDE.md, "What still needs
#     to be done" item 2).
#
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
PATCHES="$HERE/kernel/patches/t815-arm64"
SRC="${T815_KERNEL_DIR:-$HERE/src/linux-6.12}"
OUT="${T815_KERNEL_OUT:-$HERE/out/t815-arm64}"
JOBS="$(nproc 2>/dev/null || echo 8)"
CLEAN=0

while [[ $# -gt 0 ]]; do
    case "$1" in
        --clean) CLEAN=1; shift ;;
        -j) JOBS="$2"; shift 2 ;;
        --out) OUT="$2"; shift 2 ;;
        -h|--help) sed -n '2,20p' "$0"; exit 0 ;;
        *) echo "error: unknown option: $1" >&2; exit 2 ;;
    esac
done

CROSS="${CROSS_COMPILE:-aarch64-linux-gnu-}"

echo ">>> T815 arm64 kernel build"
echo ">>> Source: $SRC"
echo ">>> Output: $OUT"
echo ">>> Patches: $PATCHES ($(ls "$PATCHES"/*.patch | wc -l) patches)"
echo ">>> Jobs: $JOBS"
echo

# Clone Linux if not present
if [[ ! -d "$SRC" ]]; then
    echo ">>> Cloning Linux 6.12.114..."
    git clone --branch v6.12.114 --depth 1 \
        https://git.kernel.org/pub/scm/linux/kernel/git/stable/linux.git "$SRC"
fi

cd "$SRC"

# Apply patches on a fresh branch
if [[ $CLEAN -eq 1 ]]; then
    echo ">>> --clean: resetting to v6.12.114"
    git checkout -- .
    git clean -fd
    git checkout v6.12.114 2>/dev/null || true
fi

CURRENT_BRANCH=$(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo "")
if [[ "$CURRENT_BRANCH" != "t815-arm64" ]]; then
    echo ">>> Creating branch t815-arm64 from v6.12.114"
    git checkout -B t815-arm64 v6.12.114
fi

# Check if patches are already applied
if git log --oneline v6.12.114..HEAD | grep -q .; then
    echo ">>> Patches already applied ($(git log --oneline v6.12.114..HEAD | wc -l) commits)"
else
    echo ">>> Applying 20 arm64 patches..."
    git am "$PATCHES"/*.patch
fi

echo
echo ">>> Configuring (defconfig + gts210ltexx)"
mkdir -p "$OUT"
make ARCH=arm64 CROSS_COMPILE="$CROSS" O="$OUT" defconfig

# Merge any config fragment if present
if [[ -f "$HERE/kernel/config/config-arm64.local" ]]; then
    make ARCH=arm64 CROSS_COMPILE="$CROSS" O="$OUT" \
        "$HERE/kernel/config/config-arm64.local"
fi

make ARCH=arm64 CROSS_COMPILE="$CROSS" O="$OUT" olddefconfig

echo
echo ">>> Building Image, modules, DTBs (-j$JOBS)"
make ARCH=arm64 CROSS_COMPILE="$CROSS" O="$OUT" -j"$JOBS" Image modules dtbs

echo
echo ">>> Installing modules"
make ARCH=arm64 CROSS_COMPILE="$CROSS" O="$OUT" INSTALL_MOD_PATH="$OUT/mod-install" \
    -j"$JOBS" modules_install

echo ">>> Packaging modules.tar.xz"
tar -C "$OUT/mod-install" -cJf "$OUT/modules.tar.xz .

echo
echo ">>> Copying artifacts"
cp "$OUT/arch/arm64/boot/Image" "$OUT/Image"
cp "$OUT/arch/arm64/boot/dts/exynos/exynos5433-gts210ltexx"*.dtb "$OUT/" 2>/dev/null || \
    echo "WARNING: gts210ltexx DTB not found — the 32-bit board DTS may be missing"
cp "$OUT/.config" "$OUT/config-release-arm64"
cp "$OUT/System.map" "$OUT/"

echo
echo ">>> Done. Artifacts in $OUT/:"
ls -la "$OUT"/Image "$OUT"/*.dtb "$OUT"/modules.tar.xz 2>/dev/null
echo
echo ">>> Kernel release: $(cat "$OUT/include/config/kernel.release" 2>/dev/null || echo 'unknown')"

#!/usr/bin/env bash
# manual-release.sh — builds a flashable package when make-release.sh fails.
# Assembles the kernel, rootfs, and boot images into a simple directory layout.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd -P)"
OUT="$ROOT/out/release/final"

mkdir -p "$OUT"

# Copy the rootfs image
if [ -f "$ROOT/out/release/rootfs/omarchy-arm64.img" ]; then
    cp "$ROOT/out/release/rootfs/omarchy-arm64.img" "$OUT/"
    cp "$ROOT/out/release/rootfs/"*.sha256 "$OUT/" 2>/dev/null || \
        sha256sum "$ROOT/out/release/rootfs/omarchy-arm64.img" > "$OUT/omarchy-arm64.img.sha256"
    echo "✓ Copied rootfs image ($(ls -lh "$OUT/omarchy-arm64.img" | awk '{print $5}'))"
else
    echo "✗ No rootfs image found"
fi

# Copy boot images
for img in boot.img recovery.img; do
    if [ -f "$ROOT/out/release/boot/$img" ]; then
        cp "$ROOT/out/release/boot/$img" "$OUT/"
        echo "✓ Copied $img"
    fi
done

# Copy kernel
if [ -f "$ROOT/out/release/kernel/Image" ]; then
    cp "$ROOT/out/release/kernel/Image" "$OUT/"
    echo "✓ Copied kernel Image"
fi

# Copy DTBs
for dtb in "$ROOT/out/release/kernel/"*.dtb; do
    [ -f "$dtb" ] && cp "$dtb" "$OUT/" && echo "✓ Copied $(basename "$dtb")"
done

# Copy modules
if [ -f "$ROOT/out/release/kernel/modules.tar.xz" ]; then
    cp "$ROOT/out/release/kernel/modules.tar.xz" "$OUT/"
    echo "✓ Copied modules"
fi

# Copy kernel config
if [ -f "$ROOT/out/release/kernel/config-release-arm64" ]; then
    cp "$ROOT/out/release/kernel/config-release-arm64" "$OUT/"
fi

# Build the Odin AP tar (boot.img + recovery.img with md5)
if [ -f "$OUT/boot.img" ] && [ -f "$OUT/recovery.img" ]; then
    cd "$OUT"
    tar -cf omarchy-tab-s2-t815-AP.tar.md5 boot.img recovery.img
    # Samsung Odin expects .tar.md5 — append md5sums
    md5sum boot.img recovery.img >> omarchy-tab-s2-t815-AP.tar.md5
    echo "✓ Built Odin AP tar"
fi

# Write SHA256SUMS
cd "$OUT"
sha256sum * > SHA256SUMS 2>/dev/null || true
echo "✓ Wrote SHA256SUMS"

echo ""
echo "Release package assembled in: $OUT"
ls -lh "$OUT/"

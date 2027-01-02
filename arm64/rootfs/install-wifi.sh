#!/bin/bash
# install-wifi.sh — the BCM4358's firmware, and a place for its two vendor
# files. Adapted from omarchy-tab-s2/image/rootfs/install-wifi.sh,
# which takes the vendor files from the tablet's dumps: this build never does.
#   - brcm/brcmfmac4358-pcie.bin: the one file of ALARM's signed
#     linux-firmware-broadcom package that brcmfmac loads on this chip.  pacman
#     downloads the package and checks its signature; the package itself is
#     not installed (the image ships no firmware package).  Pinned by sha256
#     (the owner's pin): the build stops on any other file.  Its licence,
#     LICENCE.broadcom_bcm43xx, which redistribution requires, comes from the
#     same package, at the same path as the package's.
#   - PLACEHOLDERS, never taken from the tablet's dumps (they hold its Wi-Fi
#     and Bluetooth addresses and Samsung firmware):
#       brcm/samsung-gts210ltexx/nvram_net.txt      the Wi-Fi NVRAM
#       brcm/BCM4358A3.hcd                    the Bluetooth patch RAM
#     The image only creates the links brcmfmac and hci_bcm ask for
#     (brcmfmac4358-pcie.txt, BCM.samsung,gts210ltexx.hcd).  The two files are
#     filled in either at the first boot, from the tablet's own SYSTEM
#     partition (t815-vendor-firmware.service), or by the owner at build time:
#     stage them in cache/vendor/ (nvram_net.txt, bcm4358A3_V0096.0163.hcd)
#     and they are installed, unread: only their sizes are recorded.
# Records, for finalize.sh and the MANIFEST:
#   /usr/share/t815-arm64/build/wifi.tsv   step, status, detail
set -euo pipefail

FW_PKG=linux-firmware-broadcom
FW_NAME=brcmfmac4358-pcie.bin
FW_SHA256=f04d8fdc0a0a301ccbbf543a2b470108c64ee341360f3450ed4fa9bbee04337c
STAGED=/t815/firmware
BRCM=/usr/lib/firmware/brcm
CACHE=/var/cache/pacman/pkg
B=/usr/share/t815-arm64/build

die() { printf 'install-wifi: %s\n' "$*" >&2; exit 1; }

mkdir -p "$B"
: > "$B/wifi.tsv"

# --- firmware, from the signed package ------------------------------------------
# -w: download only (the signature is checked); -dd: without its
# linux-firmware-whence dependency, which only holds the licence texts.
file="$(pacman -Sdd --print --print-format '%f' "$FW_PKG")" || die "$FW_PKG is not in the sync databases"
ver="$(pacman -Sdd --print --print-format '%v' "$FW_PKG")"
repo="$(pacman -Sdd --print --print-format '%r' "$FW_PKG")"
pacman -Swdd --noconfirm "$FW_PKG"
[ -f "$CACHE/$file" ] || die "pacman did not download $file"
install -d -m 0755 "$BRCM"
# The firmware file may be compressed (.zst) inside the package — try
# the plain name first, then the .zst variant (decompress transparently).
FW_PATH="usr/lib/firmware/brcm/$FW_NAME"
if bsdtar -xOf "$CACHE/$file" "$FW_PATH" > "$BRCM/$FW_NAME.t815" 2>/dev/null; then
    :
elif bsdtar -xOf "$CACHE/$file" "$FW_PATH.zst" > "$BRCM/$FW_NAME.t815.zst" 2>/dev/null; then
    zstd -d -f "$BRCM/$FW_NAME.t815.zst" -o "$BRCM/$FW_NAME.t815" && rm -f "$BRCM/$FW_NAME.t815.zst"
else
    die "no $FW_PATH (or $FW_PATH.zst) in $file"
fi
sha="$(sha256sum "$BRCM/$FW_NAME.t815" | cut -d' ' -f1)"
if [ "$sha" != "$FW_SHA256" ]; then
    rm -f "$BRCM/$FW_NAME.t815"
    die "$FW_NAME from $file: sha256 $sha, expected $FW_SHA256"
fi
mv -f "$BRCM/$FW_NAME.t815" "$BRCM/$FW_NAME"
chmod 0644 "$BRCM/$FW_NAME"
printf 'firmware: brcm/%s\tok\tfrom %s/%s %s (signed; the package is not installed), sha256 %s\n' \
    "$FW_NAME" "$repo" "$FW_PKG" "$ver" "$sha" > "$B/wifi.tsv"

# --- its licence, from the same package ---------------------------------------------
# linux-firmware-broadcom renamed the licence in 20261224-3:
#   LICENCE.broadcom_bcm43xx (underscore) -> LICENCE.broadcom-bcm43xx (hyphen)
# Try the new name first, fall back to the old.
LIC_NEW="usr/share/licenses/$FW_PKG/LICENCE.broadcom-bcm43xx"
LIC_OLD="usr/share/licenses/$FW_PKG/LICENCE.broadcom_bcm43xx"
install -d -m 0755 "/${LIC_NEW%/*}"
if bsdtar -xOf "$CACHE/$file" "$LIC_NEW" > "/$LIC_NEW" 2>/dev/null; then
    LIC="$LIC_NEW"
elif bsdtar -xOf "$CACHE/$file" "$LIC_OLD" > "/$LIC_OLD" 2>/dev/null; then
    LIC="$LIC_OLD"
else
    die "no $LIC_NEW or $LIC_OLD in $file"
fi
[ -s "/$LIC" ] || die "$LIC is empty in $file"
chmod 0644 "/$LIC"
printf 'licence: /%s\tok\tfrom %s %s\n' "$LIC" "$FW_PKG" "$ver" >> "$B/wifi.tsv"
rm -f "$CACHE/$file"   # 20 MiB that serve no more

# --- the two vendor files: links now, files by placeholder ---------------------------
missing=""
install -d -m 0755 "$BRCM/samsung-gts210ltexx"
ln -sfn samsung-gts210ltexx/nvram_net.txt "$BRCM/brcmfmac4358-pcie.txt"
ln -sfn BCM4358A3.hcd "$BRCM/BCM.samsung,gts210ltexx.hcd"

if [ -s "$STAGED/nvram_net.txt" ]; then
    install -m 0644 "$STAGED/nvram_net.txt" "$BRCM/samsung-gts210ltexx/nvram_net.txt"
    printf 'nvram: brcm/samsung-gts210ltexx/nvram_net.txt\tstaged by the owner\t%s bytes; brcm/brcmfmac4358-pcie.txt -> samsung-gts210ltexx/nvram_net.txt\n' \
        "$(wc -c < "$BRCM/samsung-gts210ltexx/nvram_net.txt")" >> "$B/wifi.tsv"
else
    missing="$missing brcm/samsung-gts210ltexx/nvram_net.txt"
    printf 'nvram: brcm/samsung-gts210ltexx/nvram_net.txt\tMISSING\tplaceholder: copied at first boot from SYSTEM by t815-vendor-firmware.service\n' >> "$B/wifi.tsv"
fi
if [ -s "$STAGED/bcm4358A3_V0096.0163.hcd" ]; then
    install -m 0644 "$STAGED/bcm4358A3_V0096.0163.hcd" "$BRCM/BCM4358A3.hcd"
    printf 'patchram: brcm/BCM4358A3.hcd\tstaged by the owner\t%s bytes; brcm/BCM.samsung,gts210ltexx.hcd -> BCM4358A3.hcd\n' \
        "$(wc -c < "$BRCM/BCM4358A3.hcd")" >> "$B/wifi.tsv"
else
    missing="$missing brcm/BCM4358A3.hcd"
    printf 'patchram: brcm/BCM4358A3.hcd\tMISSING\tplaceholder: copied at first boot from SYSTEM by t815-vendor-firmware.service\n' >> "$B/wifi.tsv"
fi
if [ -n "$missing" ]; then
    # Read on the tablet: what the owner has to provide, and where.
    {
        echo "# PLACEHOLDER: this image lacks the tablet's vendor files (never taken from its dumps):"
        # shellcheck disable=SC2086
        for f in $missing; do echo "#   /usr/lib/firmware/$f"; done
        echo "# Either t815-vendor-firmware.service copies them at the first boot from the tablet's"
        echo "# SYSTEM partition, or they are staged in cache/vendor/ before tools/build (see docs)."
    } > /usr/share/t815-arm64/VENDOR-FILES-MISSING
fi
echo "install-wifi: $FW_NAME ($FW_PKG $ver, sha256 ok); vendor files missing:${missing:- none}"

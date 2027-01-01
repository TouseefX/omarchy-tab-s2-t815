# Porting Guide: omarchy-tab-s2-t810 → omarchy-tab-s2-t815

This document describes the port of [omarchy-tab-s2-t810](https://github.com/BruninTech/omarchy-tab-s2-t810)
(SM-T810, Wi-Fi) to **omarchy-tab-s2-t815** (SM-T815N0, LTE, European, revision 6).

## Background

The Samsung Galaxy Tab S2 9.7 comes in two variants that are **hardware-identical** except for
the cellular modem:

| | SM-T810 (`gts210wifi`) | SM-T815 (`gts210ltexx`) |
|---|---|---|
| SoC | Exynos 5433 (4×A53 + 4×A57) | same |
| Panel | ANA38401 9.7" 2048×1536 | same |
| Battery | SM5703, 5870 mAh, 4350 mV | same |
| Wi-Fi/BT | BCM4358 | same |
| Audio codec | WM1814 | WM1814 + **AIF2** (baseband) |
| Light sensor | Dyna-Image CS5032 (0x1c) | **CS5032** (0x1c) — same! |
| Cellular | none (Wi-Fi only) | **Shannon SS333 LTE modem** (MIPI-LLI/SPI4) |
| Firmware | T810XXS2DTK2 | T815N0KOS2CTJ3 |

> **Correction:** The bunnyloader-t815 port incorrectly stated the SM-T815 uses a Capella CM36652
> light sensor. The actual stock DTS (`exynos5433-gts210_eur_open_06.dts` from the universal5433
> 3.10 vendor kernel) shows the 9.7" LTE uses the **same CS5032 at 0x1c** as the 9.7" Wi-Fi.
> The CM36652 is only on the 8.0" SM-T715 (`gts28ltexx`), not the 9.7" SM-T815. This port uses
> CS5032, confirmed by your stock PARAM and the vendor DTS.

The bootloader is already done: [TouseefX/Bunnyloader-t815](https://github.com/TouseefX/Bunnyloader-t815)
provides the arm64 loader (`kboot-t815`) that switches the Exynos 5433 from AArch32 to AArch64.
The bunnyloader-t815 kernel patches were reported as broken and are **not used**; instead, this
port takes the **verified-working** bnuuyloader-t810 arm64 kernel patches and adapts them.

## What was done

### 1. Mechanical port (376 files changed, 170 files renamed)

A systematic find-and-replace was applied across the entire repository:

| Old | New | Context |
|---|---|---|
| `gts210wifi` | `gts210ltexx` | Device codename |
| `SM-T810` | `SM-T815` | Model number |
| `T810XXS2DTK2` | `T815N0KOS2CTJ3` | Firmware version |
| `T8K1` | `T8L1` | PARAM slot magic |
| `kboot-t810` | `kboot-t815` | Bootloader name |
| `bnuuyloader-t810` | `Bunnyloader-t815` | Loader repo |
| `t810` → `t815` | `T810` → `T815` | All prefixes (services, scripts, configs, paths) |

### 2. Arm64 kernel patches (21 patches in `kernel/patches/t815-arm64/`)

**Base:** bnuuyloader-t810's verified arm64 patches (0001–0019), with `gts210wifi`→`gts210ltexx`.

**Added/replaced for LTE hardware:**

| Patch | Change | Why |
|---|---|---|
| `0009` (new) | Shannon `modem_v1` builds on arm64 | T810 has no modem; T815 has Shannon SS333 LTE |
| `0017` (same as t810) | CS5032 light sensor driver | **Same sensor** — 9.7" LTE uses CS5032, not CM36652 |
| `0018` (replaced) | WM1814 with **AIF2** baseband + jack detect | T810 omits AIF2 (no modem); T815 needs it for call audio |
| `0020` (new) | **gts210ltexx** DTS: panel, battery, LTE modem, ALS | Comprehensive device tree for the LTE tablet |
| `0021` (new) | Shannon SS333 modem nodes for the 32-bit board DTS | GPIO pins, SPI4 boot link, MIPI-LLI — from vendor DTS |

### 3. 32-bit board DTS

The mainline board DTS (`exynos5433-gts210ltexx.dts`) already exists — it was created by the
t810's bringup patch 0006 (renamed from `gts210wifi`). This is a complete mainline DTS with
panel, touch, audio, sensors, battery, Wi-Fi/BT, etc.

Patch `0021` adds the Shannon SS333 modem nodes (GPIO pins, SPI4 boot link) extracted from
the universal5433 vendor kernel's `exynos5433-modem-ss333.dtsi`, adapted to mainline bindings.

Source: `universal5433/android_kernel_samsung_universal5433` (lineage-18.1 branch, 3.10.109 kernel)
- `arch/arm/boot/dts/exynos5433-gts210_eur_open_06.dts` — the European rev 6 DTS for SM-T815N0
- `arch/arm/boot/dts/exynos5433-modem-ss333.dtsi` — the Shannon SS333 modem nodes

### 4. Audio UCM configuration (Voice Call for LTE)

Added Voice Call use cases for call audio bridged through WM1814 AIF2:
- `VoiceCall.conf` — wideband (16 kHz)
- `VoiceCallNB.conf` — narrowband (8 kHz)

Uses ASRC2 (downlink modem→codec) and ASRC1/LHPF1 (uplink mic→modem).

### 5. PARAM validation (from your real stock PARAM)

Your stock PARAM file (`PARAM-stock.bin.txt`, 8 MiB, from 2016 factory firmware) was analyzed:

- **SHA256 of first 7,340,032 bytes:** `8005857fc62b10bdc0c982b110ec1cdfcb20a89f897ba4178130d3f4004fcd11`
- **29 tar members** (Samsung's boot pictures: logo.jpg, download.jpg, warning.jpg, etc.)
- All member hashes written to `boot/golden/stock.members`
- `boot/golden/stock.sha256` updated with the real hash
- `loader.sha256` is a TODO — forge the loader with `build_kboot.py --prod`, then hash it

### 6. Rescue patch

The `t815.paramrescue` rescue functionality (from bunnyloader-t815's rescue patch) was **already
included** — the port-rename script converted the existing t810 rescue to t815 throughout
`boot/initramfs/init`, `boot/build-initramfs.sh`, `boot/README.md`, and `boot/tests/`.

### 7. Modem daemon (cbd + rild)

The SM-T815N0's proprietary modem boot daemon is **cbd** (CP Boot Daemon), which works alongside
**rild** (Radio Interface Layer Daemon) and **libsec-ril.so**. Service files created:
- `t815-cbd.service` — loads CP firmware into the Shannon modem
- `t815-rild.service` — Radio Interface Layer
- `t815-cycle` — stops modem services before reboot (safety guard)

The cbd binary, rild, and libsec-ril.so must be extracted from the stock T815N0KOS2CTJ3
SYSTEM partition.

## What still needs to be done

### Critical (before first boot)

1. **Forge the loader** and update `boot/golden/loader.sha256`:
   ```bash
   # Build the kboot-t815 loader with bunnyloader-t815
   cd bunnyloader-t815/t815/loader
   python3 -I scripts/build_kboot.py --prod --name kboot-t815 --verify
   # Hash the first 7,340,032 bytes
   head -c 7340032 kboot-t815.param | sha256sum
   ```

2. **Extract modem reserved-memory ranges** — the Shannon CP needs RAM carveouts
   (`cp-shmem`, `cp-guard`). Extract exact addresses from your stock `boot.img` DTB:
   ```bash
   # Extract the stock DTB from boot.img
   adb pull /dev/block/by-name/BOOT stock-boot.img
   # Or from your PARAM/firmware dump
   ```

3. **Build the kernel** — apply the 21 arm64 patches to Linux 6.12:
   ```bash
   bash kernel/build-t815-kernel.sh
   ```

4. **Extract modem userspace** from stock T815N0KOS2CTJ3:
   - `/system/bin/cbd` — CP Boot Daemon
   - `/system/bin/rild` — Radio Interface Layer Daemon
   - `/system/lib/libsec-ril.so` — Samsung RIL library
   - CP firmware from `/dev/block/by-name/RADIO`

### Important (for full functionality)

5. **Mobile data / dialer tiles** — add Modem, Mobile Data, and dialer tiles to Omarchy Mobile
6. **GPS** — the t815 has a BCM4752 GPS (same as t715)
7. **Health check** — add modem checks to `t815-arm64-health`
8. **Sleep** — add modem hooks to `t815-sleep` (stop cbd before suspend, restart after resume)

## Safety rules

- **Never write** `BOOTLOADER`, `EFS`, `RADIO`, `m9kefs1-3`, or `BOTA`
- **Stop cbd/rild** before rebooting into test images (`t815-cycle` enforces this)
- **Exact SKU match:** Only flash loaders built from your own unit's PARAM

## Key files

| File | What |
|---|---|
| `kernel/patches/t815-arm64/` | 21 arm64 kernel patches (0001–0021) |
| `kernel/dts/exynos5433-gts210ltexx-hw.dtsi` | Reference DTS overlay (hardware specs) |
| `kernel/build-t815-kernel.sh` | Kernel build script |
| `boot/golden/stock.sha256` | Your PARAM's real SHA256 |
| `boot/golden/stock.members` | All 29 PARAM member hashes |
| `arm64/rootfs/overlay/etc/systemd/system/t815-cbd.service` | CP Boot Daemon service |
| `arm64/rootfs/overlay/etc/systemd/system/t815-rild.service` | RIL service |
| `arm64/rootfs/overlay/usr/local/sbin/t815-cycle` | Modem stop guard |

# Kernel patches (SM-T815 arm64 — `gts210ltexx`)

The **active 64-bit ARM64 kernel** that boots on the Samsung Galaxy Tab S2 9.7 LTE
(`SM-T815` / `SM-T815N0` / `gts210ltexx`, Exynos 5433) is built from the 20 patches
in `patches/t815-arm64/`, applied on top of mainline Linux 6.12.

## What these patches are

The patches are a **port of the verified SM-T810 arm64 kernel** (from
`BruninTech/bnuuyloader-t810`'s `t810/kernel/`) to the `gts210ltexx` device,
with the LTE-specific hardware support added back from the SM-T715 reference.

Since the SM-T810 (Wi-Fi) and SM-T815 (LTE) are the same tablet — same Exynos 5433
SoC, same ANA38401 9.7" panel, same SM5703 battery/charger, same WM1814 codec,
same BCM4358 Wi-Fi/BT — the port is mostly a device-name rename, with four patches
that differ for the LTE hardware:

| Patch | What | Source |
|---|---|---|
| `0001`–`0008`, `0010`–`0016`, `0019` | Arm64 bringup: MCT, SMP without PSCI, board DTS, A57 clocks, no System MMU, CPU hot-unplug/suspend, cpuidle, energy model, USB OTG, MFC, ASV guard | bnuuyloader-t810 (verified working), renamed `gts210wifi`→`gts210ltexx` |
| `0009` | **Shannon LTE modem** (`modem_v1`) build on arm64 | bunnyloader-t815 (t810 has no modem — Wi-Fi-only) |
| `0017` | **CM36652** RGB/proximity light sensor driver | bunnyloader-t815 (t810 uses CS5032 — different sensor) |
| `0018` | **WM1814 with AIF2** baseband voice routing + jack detection | bunnyloader-t815 (t810 omits AIF2 — no modem) |
| `0020` | **gts210ltexx** comprehensive DTS: panel, battery, LTE modem, ALS | bunnyloader-t815 |

> **Why not the bunnyloader-t815 kernel folder directly?** The bunnyloader-t815
> `t815/kernel/` patches were assembled as a standalone set and reported as broken
> and unstable. This repository takes the **proven-working** bnuuyloader-t810 arm64
> patches as the base (they boot the SM-T810 in 64 bits with all eight cores),
> applies the mechanical `gts210wifi`→`gts210ltexx` rename, and adds only the four
> LTE-specific patches. The result is the same verified kernel, ported.

## The 32-bit board DTS

The arm64 board DTS (`arch/arm64/boot/dts/exynos/exynos5433-gts210ltexx.dts`)
includes the 32-bit board file:
```
#include <arm/samsung/exynos5433-gts210ltexx.dts>
```

This 32-bit DTS must exist in the kernel tree. It is created by the 32-bit
bringup patch in `kernel/patches/t815-bringup/` (ported from `t810-bringup/0006`).
The 32-bit DTS describes the hardware that is identical between the 32-bit and
64-bit kernels: the register map, interrupts, I2C buses, GPIO pins, panel
geometry, touch, Wi-Fi/BT, audio, sensors, and battery.

> **TODO:** The 32-bit DTS for `gts210ltexx` must be created by adapting the
> `exynos5433-gts210wifi.dts` (from `t810-bringup/0006`) with:
> - `compatible = "samsung,gts210ltexx", "samsung,exynos5433"`
> - Shannon modem nodes (MIPI-LLI, SPI4, SS333)
> - CM36652 sensor at I2C 0x60 (instead of CS5032 at 0x1c)
> - WM1814 AIF2 DAI link (baseband voice)
>
> Extract exact pin assignments, I2C bus numbers, and reserved-memory ranges
> from your unit's stock `boot.img` DTB (`T815N0KOS2CTJ3`).

## Building the kernel

```bash
# Clone Linux 6.12
git clone --branch v6.12.114 --depth 1 \
    https://git.kernel.org/pub/scm/linux/kernel/git/stable/linux.git src/linux-6.12

# Create a branch and apply the arm64 patches
git -C src/linux-6.12 switch -c t815-arm64
git -C src/linux-6.12 am "$PWD"/kernel/patches/t815-arm64/*.patch

# Build (arm64)
make ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- defconfig
make ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- -j$(nproc) Image modules dtbs
```

Or use the build script:
```bash
bash kernel/kbuild-mainline.sh --fragment gts210ltexx_defconfig
```

The DTB to flash is `arch/arm64/boot/dts/exynos/exynos5433-gts210ltexx.dtb`.

## Patch list

| # | Patch | Summary |
|---|---|---|
| 0001 | MCT without the architected timer | Exynos 5433 has no architected timer; use the MCT |
| 0002 | Start secondary CPUs without PSCI | Exynos 5433 boots without PSCI; custom SMP enable |
| 0003 | CPU enable method binding | `samsung,exynos5433-el` enable-method for arm64 |
| 0004 | Board DTS for gts210ltexx | The 64-bit board file, including the 32-bit DTS |
| 0005 | Fix MPIDR check | Correct the secondary CPU MPIDR validation |
| 0006 | Topology without architected timer | No warning when the architected timer is absent |
| 0007 | A57 at 1.2 GHz | Safe clock cap for the A57 cluster at boot |
| 0008 | No System MMU | Disable the DECON System MMUs for arm64 |
| 0009 | modem_v1 on arm64 | **Shannon LTE modem** driver builds on arm64 |
| 0010 | CPU hot-unplug and suspend-to-RAM | A57 power-down, suspend/resume without PSCI |
| 0011 | cpuidle C2 per-core | Per-core idle state without PSCI |
| 0012 | Energy model for EAS | Energy-Aware Scheduler capacity table |
| 0013 | extcon sm5502 VBUS fix | USB OTG cable detection |
| 0014 | sm5703 USB OTG boost | USB host power from the SM5703 charger |
| 0015 | USB host through OTG | USB host mode via the MUIC |
| 0016 | MFC from ACLK_M | Feed the MFC from the ACLK_M clock |
| 0017 | CM36652 light sensor | **Capella CM36652** RGB/proximity driver |
| 0018 | WM1814 headset + AIF2 | **WM1814 with AIF2** baseband voice + jack detect |
| 0019 | ASV fuse guard | Safe-mode fallback for ASV voltage fuses |
| 0020 | gts210ltexx DTS | **Panel, battery, LTE modem, ALS** device nodes |

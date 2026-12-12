# Build a kernel for PowKiddy X35H / X35S

Open **Actions → Build X35H and X35S kernel → Run workflow** on `master`.
The default configuration includes these USB Wi-Fi drivers:

| Chipset | Module |
| --- | --- |
| RTL8188EU / RTL8188ETV | `8188eu` |
| RTL8192CU | `rtl8192cu` |
| RTL8812AU | `rtw88_8812au` |
| RTL8821CU | `rtw88_8821cu` |

Leave the additional Wi-Fi selector at `none` for these adapters. Selecting
`rtl8188fu` adds that driver when needed for another chipset.
The workflow also runs automatically after relevant pushes to `master`.

Once the build succeeds, download `x35-kernel-<run>-<attempt>` from the run's
Artifacts section or its summary link. Downloads require a GitHub sign-in.
Artifacts and diagnostic logs are retained for **one day**.

The bundle contains:

- `Image`: one ARM64 kernel shared by X35H and X35S.
- Both `rk3566-powkiddy-x35*.dtb` files; use the one for your device.
- `modules.tar.gz`: matching modules under `lib/modules/<kernel-release>`.
- `rtl8188eufw.bin`, its redistribution notice, and firmware source information.
- Debian's complete `firmware-realtek_20261019-1_all.deb` firmware package.
- Kernel configuration, symbol information, build identity, and SHA-256 hashes.
- `INSTALL.txt`: instructions for installing onto an existing X35 dArkOS card.

This is not a complete SD-card image. Keep the existing X35 U-Boot and boot
configuration. Install the matching modules with the kernel; replacing `Image`
alone can leave USB Wi-Fi and other module-based drivers unavailable. Install
the firmware package into the root filesystem with `dpkg-deb --extract` along
with the modules. This includes Wi-Fi, Bluetooth, Ethernet, and other Realtek
firmware from the pinned package; firmware alone does not add kernel drivers.
The package is from Debian Forky/Sid and does not change the Trixie OS base.
Use a spare card for the first hardware test.

The build uses Ubuntu 22.04's AArch64 GCC toolchain and the patched
`rk3566_optimized_linux_defconfig`, with USB OTG and Android RNDIS host support
enabled. It builds only the X35H and X35S DTBs. A successful workflow confirms
compilation and selected device-tree properties, not physical device behavior.

For a local Linux build, install the dependencies listed in the workflow and run:

```sh
bash scripts/build-x35.sh
# Optional additional driver for another chipset:
EXTRA_WIFI=rtl8188fu bash scripts/build-x35.sh
```

Use a fresh checkout for each build. Vendor Wi-Fi drivers require an in-source
build, so generated kernel files are written alongside the source. Packaging
uses `modules-stage/` and `dist/x35/`.

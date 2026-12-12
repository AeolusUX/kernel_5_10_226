#!/usr/bin/env bash
# Build one kernel shared by X35H/X35S, with a DTB for each device.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
export ARCH=arm64
export CROSS_COMPILE="${CROSS_COMPILE:-aarch64-linux-gnu-}"
export KBUILD_BUILD_TIMESTAMP="$(git show -s --format=%cD HEAD)"
# Vendor Wi-Fi Makefiles use source-relative include paths and require an
# in-source build. O= breaks headers such as rtl8723ds/include/drv_types.h.
out="${PWD}"
bundle="${PWD}/dist/x35"
module_stage="${PWD}/modules-stage"
extra_wifi="${EXTRA_WIFI:-none}"

case "$extra_wifi" in
  none|rtl8188eu|rtl8188fu) ;;
  *) echo "Unsupported EXTRA_WIFI: $extra_wifi" >&2; exit 1 ;;
esac

# Explicit CC bypasses the vendor warning whitelist wrapper. GCC still reports
# diagnostics normally, without treating every new warning as a build failure.
kmake=(make ARCH="$ARCH" CROSS_COMPILE="$CROSS_COMPILE"
       CC="${CROSS_COMPILE}gcc")
"${CROSS_COMPILE}gcc" --version
"${kmake[@]}" rk3566_optimized_linux_defconfig
scripts/config --file "$out/.config" \
  --set-str LOCALVERSION '-x35' --disable LOCALVERSION_AUTO \
  --enable IKCONFIG --enable IKCONFIG_PROC --enable MODULES \
  --enable USB --enable USB_OTG --enable USB_DWC3 \
  --enable USB_DWC3_DUAL_ROLE --enable PHY_ROCKCHIP_INNO_USB2 \
  --enable USB_USBNET --enable USB_NET_RNDIS_HOST \
  --enable USB_NET_CDCETHER --enable USB_NET_CDC_NCM \
  --enable ROCKCHIP_RK3566T --enable LEDS_AW200XX
if [[ "$extra_wifi" == rtl8188eu ]]; then
  scripts/config --file "$out/.config" --module RTL8188EU
elif [[ "$extra_wifi" == rtl8188fu ]]; then
  scripts/config --file "$out/.config" --module RTL8188FU
fi
"${kmake[@]}" olddefconfig

for option in RTL8188EU RTL8192CU RTW88_8812AU RTW88_8821CU; do
  grep -qx "CONFIG_${option}=m" "$out/.config" || {
    echo "Required USB Wi-Fi driver CONFIG_${option} was not enabled" >&2
    exit 1
  }
done
(cd x35-firmware && sha256sum -c SHA256SUMS)
firmware_deb='firmware-realtek_20261019-1_all.deb'
test "$(dpkg-deb -f "x35-firmware/$firmware_deb" Package)" = firmware-realtek
test "$(dpkg-deb -f "x35-firmware/$firmware_deb" Version)" = 20261019-1
test "$(dpkg-deb -f "x35-firmware/$firmware_deb" Architecture)" = all

for option in USB_OTG USB_DWC3_DUAL_ROLE PHY_ROCKCHIP_INNO_USB2 \
              USB_NET_RNDIS_HOST ROCKCHIP_RK3566T; do
  grep -qx "CONFIG_${option}=y" "$out/.config" || {
    echo "Required kernel option CONFIG_${option} was not enabled" >&2
    exit 1
  }
done
if [[ "$extra_wifi" != none ]]; then
  option="${extra_wifi^^}"
  grep -qx "CONFIG_${option}=m" "$out/.config" || {
    echo "Requested Wi-Fi driver CONFIG_${option} was not enabled" >&2
    exit 1
  }
fi

# Build only the two required DTBs: the inherited DTS Makefile also lists
# unrelated boards whose source files are not part of the X35 adaptation.
# Compile RTW88 first so any backport API errors are caught before the full
# kernel build. Final modpost below still checks against the complete kernel.
"${kmake[@]}" -j"$(nproc)" modules_prepare
"${kmake[@]}" -j"$(nproc)" M=drivers/net/wireless/realtek/rtw88 \
  KBUILD_MODPOST_WARN=1 modules
"${kmake[@]}" -j"$(nproc)" Image modules \
  rockchip/rk3566-powkiddy-x35h.dtb \
  rockchip/rk3566-powkiddy-x35s.dtb

release="$(cat "$out/include/config/kernel.release")"
"${kmake[@]}" modules_install INSTALL_MOD_PATH="$module_stage" \
  INSTALL_MOD_STRIP=1 DEPMOD=true
find "$module_stage/lib/modules/$release" -maxdepth 1 -type l \
  \( -name build -o -name source \) -delete
depmod -b "$module_stage" -F "$out/System.map" "$release"

mkdir -p "$bundle"
cp "$out/arch/arm64/boot/Image" "$bundle/Image"
for variant in x35h x35s; do
  dtb="$out/arch/arm64/boot/dts/rockchip/rk3566-powkiddy-${variant}.dtb"
  test "$(fdtget "$dtb" /usbdrd/dwc3@fcc00000 status)" = okay
  test "$(fdtget "$dtb" /usbdrd/dwc3@fcc00000 dr_mode)" = otg
  cp "$dtb" "$bundle/"
done
cp "$out/.config" "$bundle/kernel.config"
cp "$out/System.map" "$bundle/System.map"
cp "$out/Module.symvers" "$bundle/Module.symvers"
cp x35-firmware/rtl8188eufw.bin "$bundle/rtl8188eufw.bin"
cp x35-firmware/LICENCE.rtlwifi-firmware.txt "$bundle/LICENCE.rtlwifi-firmware.txt"
cp x35-firmware/SOURCE.txt "$bundle/firmware-source.txt"
cp "x35-firmware/$firmware_deb" "$bundle/$firmware_deb"
tar -C "$module_stage" -czf "$bundle/modules.tar.gz" lib/modules
for driver in \
  rockchip_wlan/rtl8188eu/8188eu.ko \
  realtek/rtlwifi/rtl8192cu/rtl8192cu.ko \
  realtek/rtw88/rtw88_8812au.ko \
  realtek/rtw88/rtw88_8821cu.ko; do
  test -s "$module_stage/lib/modules/$release/kernel/drivers/net/wireless/$driver"
done
{
  printf 'Commit: %s\nKernel release: %s\nExtra Wi-Fi: %s\n' \
    "$(git rev-parse HEAD)" "$release" "$extra_wifi"
  echo 'Default Wi-Fi: RTL8188EU/ETV, RTL8192CU, RTL8812AU, RTL8821CU (modules)'
  echo 'Firmware package: firmware-realtek 20261019-1 (architecture all)'
  "${CROSS_COMPILE}gcc" --version | head -n 1
} > "$bundle/build-info.txt"
cat > "$bundle/INSTALL.txt" <<EOF
X35H / X35S kernel bundle
Kernel release: $release

This is a kernel update bundle, not a flashable SD-card image.
Back up the existing boot files before testing, preferably on a spare SD card.

1. Replace Image on the dArkOS BOOT partition with this bundle's Image.
2. Copy rk3566-powkiddy-x35h.dtb for X35H, or rk3566-powkiddy-x35s.dtb
   for X35S, to BOOT. Keep extlinux/extlinux.conf pointed at that device's DTB.
3. From Linux, extract modules.tar.gz into the dArkOS root filesystem's root
   directory. It supplies lib/modules/$release, not files for EASYROMS.
   For a running handheld, extraction as root followed by a reboot is required.
4. From Linux, extract firmware-realtek_20261019-1_all.deb into the root
   filesystem using dpkg-deb --extract. This copies the firmware payload and
   copyright information without running package-maintainer scripts.
   rtl8188eufw.bin is also included separately and matches the Debian package.

The workflow verifies compilation and DTB settings. Boot, display, controls,
audio, USB role detection, and Wi-Fi still need testing on each handheld.
EOF
(cd "$bundle" && sha256sum Image *.dtb modules.tar.gz kernel.config \
  System.map Module.symvers build-info.txt INSTALL.txt rtl8188eufw.bin \
  LICENCE.rtlwifi-firmware.txt firmware-source.txt "$firmware_deb" > SHA256SUMS)
echo "Packaged $release for X35H and X35S in $bundle"

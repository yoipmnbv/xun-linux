#!/usr/bin/env bash
# xun, этап 1: лог ядра на экране. Запускать из папки Redmi10c.
set -euo pipefail
ROOT="$PWD"; L="$ROOT/out/src/linux"; K="$ROOT/out/build/xun"; IR="$K/ir"
mkdir -p "$K" "$ROOT/out/src"
[ -d "$L/.git" ] || git clone --branch v7.3 --depth 1 https://git.kernel.org/pub/scm/linux/kernel/git/stable/linux.git "$L"
git -C "$L" checkout -q -- . && git -C "$L" clean -qfd
git -C "$L" apply "$ROOT/kernel.patch"
D="$L/arch/arm64/boot/dts/qcom"
cat > "$D/sm6225-xiaomi-xun.dts" <<'DTS'
// SPDX-License-Identifier: BSD-3-Clause
// Redmi Pad SE (xun), этап 1: только лог ядра на экране
/dts-v1/;
#include "sm6225.dtsi"

/ {
	model = "Xiaomi Redmi Pad SE";
	compatible = "xiaomi,xun", "qcom,sm6225";
	chassis-type = "tablet";

	qcom,msm-id = <0x206 0x10000>;
	qcom,board-id = <0x20022 0>;

	memory@40000000 {
		device_type = "memory";
		reg = <0x0 0x40000000 0x0 0x3bb00000>,
		      <0x0 0x80000000 0x0 0xc0000000>,
		      <0x1 0x40000000 0x1 0x00000000>;
	};

	chosen {
		#address-cells = <2>;
		#size-cells = <2>;
		ranges;
		stdout-path = "framebuffer0";

		framebuffer0: framebuffer@5c000000 {
			compatible = "simple-framebuffer";
			reg = <0x0 0x5c000000 0x0 (1200 * 1920 * 4)>;
			width = <1200>;
			height = <1920>;
			stride = <(1200 * 4)>;
			format = "a8r8g8b8";
		};
	};

	reserved-memory {
		splash@5c000000 {
			reg = <0x0 0x5c000000 0x0 0x00f00000>;
			no-map;
		};
	};
};
DTS
cat >> "$D/sm6225-xiaomi-xun.dts" <<'DTS'

/* этап 2: USB gadget (взято из DTS fog, PMIC pm6125) */
&rpm_requests {
	regulators-0 {
		compatible = "qcom,rpm-pm6125-regulators";

		pm6125_l12a: l12 {
			regulator-min-microvolt = <1624000>;
			regulator-max-microvolt = <1984000>;
		};

		pm6125_l15a: l15 {
			regulator-min-microvolt = <2920000>;
			regulator-max-microvolt = <3232000>;
		};
	};
};

&usb_dwc3 {
	status = "okay";
	dr_mode = "peripheral";
	maximum-speed = "high-speed";
	phys = <&usb_hsphy>;
	phy-names = "usb2-phy";
	/delete-property/ usb-role-switch;
	/delete-property/ iommus;
};

&usb_hsphy {
	compatible = "qcom,usb-snps-femto-v2-phy";
	clocks = <&rpmcc RPM_SMD_XO_CLK_SRC>, <&gcc GCC_AHB2PHY_USB_CLK>;
	clock-names = "ref", "cfg_ahb";
	resets = <&gcc GCC_QUSB2PHY_PRIM_BCR>;
	vdda-pll-supply = <&pm6125_l12a>;
	vdda18-supply = <&pm6125_l12a>;
	vdda33-supply = <&pm6125_l15a>;
	/delete-property/ nvmem-cells;
	/delete-property/ nvmem-cell-names;
	/delete-property/ vdd-supply;
	/delete-property/ vdda-phy-dpdm-supply;
	status = "okay";
};
DTS
echo 'dtb-$(CONFIG_ARCH_QCOM) += sm6225-xiaomi-xun.dtb' >> "$D/Makefile"
rm -rf "$IR"; mkdir -p "$IR"/{bin,dev,proc,sys}
cp /bin/busybox "$IR/bin/"
cat > "$IR/init" <<'INIT'
#!/bin/busybox sh
/bin/busybox mount -t devtmpfs dev /dev
/bin/busybox mount -t proc proc /proc
/bin/busybox mount -t sysfs sys /sys
exec >/dev/tty0 2>&1
/bin/busybox echo "HELLO FROM XUN"
/bin/busybox --install -s /bin
export PATH=/bin
mount -t configfs none /sys/kernel/config
G=/sys/kernel/config/usb_gadget/xun
mkdir -p $G/strings/0x409 $G/configs/c.1 $G/functions/acm.usb0
echo 0x1d6b > $G/idVendor
echo 0x0104 > $G/idProduct
echo xun > $G/strings/0x409/serialnumber
echo "Xun Linux" > $G/strings/0x409/product
ln -s $G/functions/acm.usb0 $G/configs/c.1/
n=0
while [ -z "$(ls /sys/class/udc)" ] && [ $n -lt 30 ]; do sleep 1; n=$((n+1)); done
ls /sys/class/udc > $G/UDC && echo "USB OK: $(cat $G/UDC)" || echo "USB FAIL: no UDC"
while true; do
  [ -c /dev/ttyGS0 ] && TERM=dumb setsid sh -c 'stty cols 100 rows 40; exec sh -i </dev/ttyGS0 >/dev/ttyGS0 2>&1'
  sleep 2
done
INIT
chmod 755 "$IR/init"
(cd "$IR" && find . | cpio -o -H newc | gzip > "$K/rd.gz")

cp "$ROOT/kernel.config" "$K/.config"
"$L/scripts/config" --file "$K/.config" -e FB -e FB_SIMPLE -e FRAMEBUFFER_CONSOLE \
  -e FRAMEBUFFER_CONSOLE_ROTATION -e CONFIGFS_FS -e USB_GADGET -e USB_CONFIGFS -e USB_CONFIGFS_ACM -d DRM_MSM -d DRM_SIMPLEDRM
"$L/scripts/config" --file "$K/.config" -e BLK_DEV_INITRD --set-str INITRAMFS_SOURCE "$IR" \
  -e CMDLINE_FORCE --set-str CMDLINE "console=tty0 clk_ignore_unused pd_ignore_unused fbcon=rotate:3 loglevel=8 panic=5"
make -C "$L" O="$K" ARCH=arm64 olddefconfig
make -C "$L" O="$K" ARCH=arm64 -j6 Image.gz qcom/sm6225-xiaomi-xun.dtb

[ -d "$ROOT/out/src/mkbootimg" ] || git clone --depth 1 https://android.googlesource.com/platform/system/tools/mkbootimg "$ROOT/out/src/mkbootimg"
# прокладка: x0 = наш DTB, затем прыжок в ядро (+2 МБ)
python3 - "$K/arch/arm64/boot/Image" "$K/arch/arm64/boot/dts/qcom/sm6225-xiaomi-xun.dtb" "$K/shim" <<'PY'
import sys,struct,gzip
img=open(sys.argv[1],'rb').read(); dtb=open(sys.argv[2],'rb').read()
M=0x200000
assert len(dtb) < M-0x1000
size=M+struct.unpack_from('<Q',img,16)[0]
h=struct.pack('<IIQQQQQQ4sI',0x14000010,0xd503201f,0,size,0xa,0,0,0,b'ARMd',0)
code=struct.pack('<II',0x10007e00,0x1407ffef)
blob=(h+code).ljust(0x1000,b'\0')+dtb
blob=blob.ljust(M,b'\0')+img
open(sys.argv[3],'wb').write(gzip.compress(blob))
PY
cat "$K/shim" "$K/arch/arm64/boot/dts/qcom/sm6225-xiaomi-xun.dtb" > "$K/kernel-dtb"
python3 "$ROOT/out/src/mkbootimg/mkbootimg.py" --header_version 3 --os_version 16.0.0 --os_patch_level 2026-06 \
  --kernel "$K/kernel-dtb" --ramdisk "$K/rd.gz" \
  --cmdline 'console=tty0 clk_ignore_unused pd_ignore_unused fbcon=rotate:3 loglevel=8' \
  -o "$ROOT/out/boot-xun-linux.img"
ls -lh "$ROOT/out/boot-xun-linux.img"

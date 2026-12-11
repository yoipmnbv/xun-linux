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
echo 'dtb-$(CONFIG_ARCH_QCOM) += sm6225-xiaomi-xun.dtb' >> "$D/Makefile"
cp "$ROOT/kernel.config" "$K/.config"
"$L/scripts/config" --file "$K/.config" -e FB -e FB_SIMPLE -e FRAMEBUFFER_CONSOLE \
  -e FRAMEBUFFER_CONSOLE_ROTATION -d DRM_MSM -d DRM_SIMPLEDRM
make -C "$L" O="$K" ARCH=arm64 olddefconfig
make -C "$L" O="$K" ARCH=arm64 -j6 Image.gz qcom/sm6225-xiaomi-xun.dtb

rm -rf "$IR"; mkdir -p "$IR"/{bin,dev,proc,sys}
cp /bin/busybox "$IR/bin/"
cat > "$IR/init" <<'INIT'
#!/bin/busybox sh
/bin/busybox mount -t devtmpfs dev /dev
/bin/busybox mount -t proc proc /proc
/bin/busybox mount -t sysfs sys /sys
exec >/dev/tty0 2>&1
/bin/busybox echo "HELLO FROM XUN"
while true; do /bin/busybox sleep 10; /bin/busybox echo alive; done
INIT
chmod 755 "$IR/init"
(cd "$IR" && find . | cpio -o -H newc | gzip > "$K/rd.gz")

[ -d "$ROOT/out/src/mkbootimg" ] || git clone --depth 1 https://android.googlesource.com/platform/system/tools/mkbootimg "$ROOT/out/src/mkbootimg"
cat "$K/arch/arm64/boot/Image.gz" "$K/arch/arm64/boot/dts/qcom/sm6225-xiaomi-xun.dtb" > "$K/kernel-dtb"
python3 "$ROOT/out/src/mkbootimg/mkbootimg.py" --header_version 3 \
  --kernel "$K/kernel-dtb" --ramdisk "$K/rd.gz" \
  --cmdline 'console=tty0 clk_ignore_unused pd_ignore_unused fbcon=rotate:1 loglevel=8' \
  -o "$ROOT/out/boot-xun-linux.img"
ls -lh "$ROOT/out/boot-xun-linux.img"

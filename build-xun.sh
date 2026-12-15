#!/usr/bin/env bash
# xun, этапы 1-4: лог на экране, USB, тач, Wi-Fi (через модем). Запускать из папки Redmi10c.
set -euo pipefail
ROOT="$PWD"; L="$ROOT/out/src/linux"; K="$ROOT/out/build/xun"; IR="$K/ir"
mkdir -p "$K" "$ROOT/out/src"
[ -d "$L/.git" ] || git clone --branch v7.3 --depth 1 https://git.kernel.org/pub/scm/linux/kernel/git/stable/linux.git "$L"
git -C "$L" checkout -q -- . && git -C "$L" clean -qfd
git -C "$L" apply "$ROOT/kernel.patch"

# --- touch: FocalTech FT8203 (SPI) driver and firmware from the xun port ----
RAW=https://raw.githubusercontent.com/shaka456/redmi_pad_se_xun_linux/xun-bringup-fixes/build
mkdir -p "$ROOT/out/fw"
curl -L --fail --retry 3 -o "$L/drivers/input/touchscreen/ft8203-spi.c" "$RAW/kernel-touch/ft8203-spi.c"
sed -i '0,/#include <drm\/drm_panel.h>/s//#include <linux\/interrupt.h>\n#include <drm\/drm_panel.h>/' "$L/drivers/input/touchscreen/ft8203-spi.c"
for f in focaltech_ts_fw_huaxing_ft8203.bin focaltech_ts_fw_boe_ft8203.bin; do
  curl -L --fail --retry 3 -o "$ROOT/out/fw/$f" "$RAW/firmware/$f"
done
python3 - "$L/drivers/input/touchscreen" <<'PY'
import sys
d=sys.argv[1]
k=open(d+'/Kconfig').read()
entry="""config TOUCHSCREEN_FT8203
	tristate "FocalTech FT8203 SPI touchscreen"
	depends on SPI && DRM
	select DRM_PANEL
	help
	  FocalTech FT8203 touch controller on SPI (Redmi Pad SE).

"""
i=k.rindex('endif')
open(d+'/Kconfig','w').write(k[:i]+entry+k[i:])
open(d+'/Makefile','a').write('\nobj-$(CONFIG_TOUCHSCREEN_FT8203)\t+= ft8203-spi.o\n')
PY
D="$L/arch/arm64/boot/dts/qcom"
cat > "$D/sm6225-xiaomi-xun.dts" <<'DTS'
// SPDX-License-Identifier: BSD-3-Clause
// Redmi Pad SE (xun), этап 1: только лог ядра на экране
/dts-v1/;
#include "sm6225.dtsi"
#include "pm6125.dtsi"
#include <dt-bindings/gpio/gpio.h>
#include <dt-bindings/input/linux-event-codes.h>
#include <dt-bindings/clock/qcom,rpmcc.h>
#include <dt-bindings/interrupt-controller/irq.h>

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
/* регуляторы и UFS из DTS fog */
&rpm_requests {
	regulators-0 {
		compatible = "qcom,rpm-pm6125-regulators";

		/* PM8008 camera-PMIC VINs (stock: vdd_l1_l2 = s6, vdd_l7 = s7).
		 * Left off: the PM8008 itself is disabled on this device (see the
		 * pmic@8 node), so these rails have no consumer. */
		pm6125_s6a: s6 {
			regulator-min-microvolt = <1352000>;
			regulator-max-microvolt = <1456000>;
		};

		pm6125_s7a: s7 {
			regulator-min-microvolt = <2040000>;
			regulator-max-microvolt = <2040000>;
		};

		pm6125_s8a: s8 {
			regulator-min-microvolt = <1064000>;
			regulator-max-microvolt = <1304000>;
		};

		pm6125_l1a: l1 {
			regulator-min-microvolt = <952000>;
			regulator-max-microvolt = <1152000>;
		};

		/* LPI_MX — LPASS island memory rail (vendor: proxy reg) */
		pm6125_l2a: l2 {
			regulator-min-microvolt = <904000>;
			regulator-max-microvolt = <904000>;
			regulator-always-on;
		};

		/* LPI_CX — LPASS island core rail (vendor: proxy reg) */
		pm6125_l3a: l3 {
			regulator-min-microvolt = <904000>;
			regulator-max-microvolt = <904000>;
			regulator-always-on;
		};

		/* UFS PHY — live Lineage 0.88 V */
		pm6125_l4a: l4 {
			regulator-min-microvolt = <880000>;
			regulator-max-microvolt = <880000>;
		};

		pm6125_l5a: l5 {
			regulator-min-microvolt = <1648000>;
			regulator-max-microvolt = <3304000>;
			regulator-allow-set-load;
		};

		pm6125_l6a: l6 {
			regulator-min-microvolt = <576000>;
			regulator-max-microvolt = <656000>;
		};

		pm6125_l7a: l7 {
			regulator-min-microvolt = <1200000>;
			regulator-max-microvolt = <1304000>;
		};

		pm6125_l8a: l8 {
			regulator-min-microvolt = <400000>;
			regulator-max-microvolt = <728000>;
		};

		pm6125_l9a: l9 {
			regulator-min-microvolt = <1800000>;
			regulator-max-microvolt = <2000000>;
			regulator-allow-set-load;
		};

		pm6125_l10a: l10 {
			regulator-min-microvolt = <1704000>;
			regulator-max-microvolt = <1904000>;
		};

		/* UFS VCCQ2 — 1.8 V */
		pm6125_l11a: l11 {
			regulator-min-microvolt = <1800000>;
			regulator-max-microvolt = <1800000>;
			regulator-allow-set-load;
		};

		pm6125_l12a: l12 {
			regulator-min-microvolt = <1624000>;
			regulator-max-microvolt = <1984000>;
		};

		pm6125_l13a: l13 {
			regulator-min-microvolt = <1504000>;
			regulator-max-microvolt = <1952000>;
		};

		pm6125_l14a: l14 {
			regulator-min-microvolt = <1704000>;
			regulator-max-microvolt = <1904000>;
			regulator-allow-set-load;
		};

		pm6125_l15a: l15 {
			regulator-min-microvolt = <2920000>;
			regulator-max-microvolt = <3232000>;
		};

		pm6125_l16a: l16 {
			regulator-min-microvolt = <1800000>;
			regulator-max-microvolt = <1904000>;
		};

		pm6125_l17a: l17 {
			regulator-min-microvolt = <1300000>;
			regulator-max-microvolt = <1304000>;
		};

		/* UFS VDDP-REF / PHY PLL — 1.232 V */
		pm6125_l18a: l18 {
			regulator-min-microvolt = <1232000>;
			regulator-max-microvolt = <1232000>;
		};

		pm6125_l19a: l19 {
			regulator-min-microvolt = <1624000>;
			regulator-max-microvolt = <3304000>;
		};

		pm6125_l20a: l20 {
			regulator-min-microvolt = <1624000>;
			regulator-max-microvolt = <3304000>;
		};

		pm6125_l21a: l21 {
			regulator-min-microvolt = <2400000>;
			regulator-max-microvolt = <3544000>;
		};

		pm6125_l22a: l22 {
			regulator-min-microvolt = <2952000>;
			regulator-max-microvolt = <3304000>;
			regulator-allow-set-load;
		};

		pm6125_l23a: l23 {
			regulator-min-microvolt = <3296000>;
			regulator-max-microvolt = <3304000>;
			regulator-always-on;
		};

		/* UFS VCC — 2.95–2.96 V */
		pm6125_l24a: l24 {
			regulator-min-microvolt = <2950000>;
			regulator-max-microvolt = <2960000>;
			regulator-allow-set-load;
		};
	};
};

/* внутренняя память xun: eMMC (sdhc_1 @4744000), питание L24 и L11 как в стоковом DT */
&{/soc} {
	sdhc_1: mmc@4744000 {
		compatible = "qcom,sm6115-sdhci", "qcom,sdhci-msm-v5";
		reg = <0x04744000 0x1000>, <0x04745000 0x1000>, <0x04748000 0x8000>;
		reg-names = "hc", "cqhci", "ice";
		interrupts = <GIC_SPI 348 IRQ_TYPE_LEVEL_HIGH>,
			     <GIC_SPI 352 IRQ_TYPE_LEVEL_HIGH>;
		interrupt-names = "hc_irq", "pwr_irq";
		clocks = <&gcc GCC_SDCC1_AHB_CLK>,
			 <&gcc GCC_SDCC1_APPS_CLK>,
			 <&rpmcc RPM_SMD_XO_CLK_SRC>,
			 <&gcc GCC_SDCC1_ICE_CORE_CLK>;
		clock-names = "iface", "core", "xo", "ice";
		resets = <&gcc GCC_SDCC1_BCR>;
		power-domains = <&rpmpd SM6115_VDDCX>;
		iommus = <&apps_smmu 0x00c0 0x0>;
		qcom,dll-config = <0x000f642c>;
		qcom,ddr-config = <0x80040868>;
		vmmc-supply = <&pm6125_l24a>;
		vqmmc-supply = <&pm6125_l11a>;
		bus-width = <8>;
		non-removable;
		mmc-hs200-1_8v;
		status = "okay";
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

/* этап 3: кнопки и тач (из DTS fog, GPIO совпадают со стоковым DT xun) */
&pon_pwrkey {
	status = "okay";
};

&pon_resin {
	linux,code = <KEY_VOLUMEDOWN>;
	status = "okay";
};

&pm6125_gpios {
	status = "okay";

	vol_up_default: vol-up-default-state {
		pins = "gpio5";
		function = "normal";
		input-enable;
		bias-pull-up;
	};
};

/ {
	gpio-keys {
		compatible = "gpio-keys";
		pinctrl-names = "default";
		pinctrl-0 = <&vol_up_default>;

		vol_up {
			label = "volume_up";
			gpios = <&pm6125_gpios 5 GPIO_ACTIVE_LOW>;
			linux,input-type = <EV_KEY>;
			linux,code = <KEY_VOLUMEUP>;
			debounce-interval = <10>;
		};
	};
};

/* тач: SPI SE0 работает только как bitbang (см. комментарий в DTS fog) */
&qupv3_id_0 {
	status = "okay";
};

&gpi_dma0 {
	status = "disabled";
};

&spi0 {
	status = "disabled";
};

/ {
	spi_gpio_ts: spi {
		compatible = "spi-gpio";
		#address-cells = <1>;
		#size-cells = <0>;

		sck-gpios = <&tlmm 2 GPIO_ACTIVE_HIGH>;
		mosi-gpios = <&tlmm 1 GPIO_ACTIVE_HIGH>;
		miso-gpios = <&tlmm 0 GPIO_ACTIVE_HIGH>;
		cs-gpios = <&tlmm 3 GPIO_ACTIVE_LOW>;
		num-chipselects = <1>;

		touchscreen@0 {
			compatible = "focaltech,ft8203";
			reg = <0>;
			spi-max-frequency = <1000000>;
			interrupt-parent = <&tlmm>;
			interrupts = <80 IRQ_TYPE_EDGE_FALLING>;
			reset-gpios = <&tlmm 86 GPIO_ACTIVE_LOW>;
			firmware-name = "focaltech_ts_fw_boe_ft8203.bin";
			pinctrl-names = "default";
			pinctrl-0 = <&ts_int_default>;
			vcc-supply = <&pm6125_l9a>;
		};
	};
};
DTS

# --- этап 4: Wi-Fi (WCN3950 через модем MPSS) ---------------------------------
for l in remoteproc_mpss wifi wlan_msa_mem pil_modem_mem rmtfs_mem modem_smp2p_in modem_smp2p_out; do
  grep -qE "(^|[[:space:]])${l}:" "$D/sm6225.dtsi" "$D/sm6115.dtsi" 2>/dev/null || {
    echo "xun-wifi: метка '$l' не найдена в sm6225.dtsi/sm6115.dtsi - поправь блок этапа 4" >&2; exit 1; }
done
cat >> "$D/sm6225-xiaomi-xun.dts" <<'DTS'

/* этап 4: Wi-Fi WCN3950 через модем (MPSS). Основание: Windows XunWifi/XunModem + стоковый DT xun */

/* сток: modem_region@4ab00000, размер 0x2c00000 */
&pil_modem_mem {
	reg = <0x0 0x4ab00000 0x0 0x2c00000>;
};

/* rmtfs: в стоке буфер динамический (sharedmem-uio без reg), в Windows - PhysAlloc */
&rmtfs_mem {
	/delete-property/ reg;
	size = <0x0 0x200000>;
	alloc-ranges = <0x0 0x80000000 0x0 0x40000000>;
};

&remoteproc_mpss {
	/* modem.mdt + modem.bNN + wlanmdsp.mbn лежат в одной папке; init копирует их с modem_a */
	firmware-name = "qcom/sm6225/xiaomi/xun/modem.mdt";
	status = "okay";
};

&wifi {
	/* стоковый icnss@c800000: cx-mx=L8, xo=L16, rfa=L17, ch0=L23 (PM6125) */
	vdd-0.8-cx-mx-supply = <&pm6125_l8a>;
	vdd-1.8-xo-supply = <&pm6125_l16a>;
	vdd-1.3-rfa-supply = <&pm6125_l17a>;
	vdd-3.3-ch0-supply = <&pm6125_l23a>;

	/* Windows-драйвер сам делает SCM assign MSA (Wlfw.c) - TZ его заранее не раздаёт */
	/delete-property/ qcom,msa-fixed-perm;

	status = "okay";
};
DTS
echo 'dtb-$(CONFIG_ARCH_QCOM) += sm6225-xiaomi-xun.dtb' >> "$D/Makefile"
rm -rf "$IR"; mkdir -p "$IR"/{bin,dev,proc,sys,lib/firmware}
cp /bin/busybox "$IR/bin/"
cp "$ROOT"/out/fw/focaltech_ts_fw_*_ft8203.bin "$IR/lib/firmware/"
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
n=0
while [ ! -b /dev/mmcblk0p91 ] && [ $n -lt 20 ]; do sleep 1; n=$((n+1)); done

xun_wifi_prep() {
  FWD=/newroot/lib/firmware/qcom/sm6225/xiaomi/xun
  BD=/newroot/lib/firmware/ath10k/WCN3990/hw1.0
  if [ ! -f $FWD/modem.mdt ]; then
    echo "WIFI: ищу modem_a/modem_b"
    for n in modem_a modem_b; do
      for p in /sys/class/block/mmcblk0p*; do
        grep -qx "PARTNAME=$n" "$p/uevent" 2>/dev/null || continue
        d=/dev/${p##*/}
        mkdir -p /mnt/modem
        if mount -t vfat -o ro "$d" /mnt/modem 2>/dev/null; then
          if [ -f /mnt/modem/image/modem.mdt ]; then
            mkdir -p $FWD
            cp -r /mnt/modem/image/. $FWD/ && echo "WIFI: прошивки скопированы с $n"
            umount /mnt/modem
            break 2
          fi
          umount /mnt/modem
        fi
      done
    done
  fi
  [ -f $FWD/modem.mdt ] || { echo "WIFI: modem.mdt не найден, Wi-Fi не заработает"; return 0; }
  mkdir -p $BD
  if [ ! -f $BD/board.bin ]; then
    if [ -f $FWD/bdwlan.bin ]; then
      cp $FWD/bdwlan.bin $BD/board.bin && echo "WIFI: board.bin <- bdwlan.bin"
    else
      f=$(ls $FWD/bdwlan.* 2>/dev/null | head -n 1)
      [ -n "$f" ] && cp "$f" $BD/board.bin && echo "WIFI: board.bin <- $f (проверь board_id в dmesg)"
    fi
  fi
  S=/newroot/etc/systemd/system
  mkdir -p $S/multi-user.target.wants /newroot/usr/local/sbin
  if [ ! -f $S/xun-modem.service ]; then
cat > /newroot/usr/local/sbin/xun-modem-ctl <<'CTL'
#!/bin/sh
for r in /sys/class/remoteproc/remoteproc*; do
  case "$(readlink -f "$r/device")" in
    *6080000*) echo "$1" > "$r/state"; echo "modem: $1 ($r)"; exit 0 ;;
  esac
done
echo "remoteproc модема не найден" >&2; exit 1
CTL
chmod 755 /newroot/usr/local/sbin/xun-modem-ctl
cat > $S/xun-rmtfs.service <<'UNIT'
[Unit]
Description=xun: rmtfs (EFS для модема)
ConditionPathExists=/dev/qcom_rmtfs_mem1
[Service]
ExecStart=/usr/bin/env rmtfs -r -P
Restart=always
RestartSec=1
UNIT
cat > $S/xun-tqftpserv.service <<'UNIT'
[Unit]
Description=xun: tqftpserv (файлы для модема, wlanmdsp.mbn)
[Service]
ExecStart=/usr/bin/env tqftpserv
Restart=always
RestartSec=1
UNIT
cat > $S/xun-pd-mapper.service <<'UNIT'
[Unit]
Description=xun: pd-mapper
[Service]
ExecStart=/usr/bin/env pd-mapper
Restart=always
RestartSec=1
UNIT
cat > $S/xun-modem.service <<'UNIT'
[Unit]
Description=xun: запуск модема (MPSS) для Wi-Fi
After=xun-rmtfs.service xun-tqftpserv.service xun-pd-mapper.service
Wants=xun-rmtfs.service xun-tqftpserv.service xun-pd-mapper.service
Before=NetworkManager.service
[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/local/sbin/xun-modem-ctl start
ExecStop=/usr/local/sbin/xun-modem-ctl stop
[Install]
WantedBy=multi-user.target
UNIT
    ln -sf ../xun-modem.service $S/multi-user.target.wants/xun-modem.service
    echo "WIFI: systemd-юниты записаны"
  fi
  sync
}
mkdir -p /newroot
if mount -t ext4 /dev/mmcblk0p91 /newroot 2>/dev/null && [ -x /newroot/sbin/init ]; then
  echo "ROOT OK, starting Debian"
  xun_wifi_prep
  mount --move /dev /newroot/dev
  mount --move /proc /newroot/proc
  mount --move /sys /newroot/sys
  exec switch_root /newroot /sbin/init </newroot/dev/console >/newroot/dev/console 2>&1
fi
echo "ROOT FAIL: rescue shell"
while true; do
  [ -c /dev/ttyGS0 ] && TERM=dumb setsid sh -c 'stty cols 100 rows 40; exec sh -i </dev/ttyGS0 >/dev/ttyGS0 2>&1'
  sleep 2
done
INIT
chmod 755 "$IR/init"
(cd "$IR" && find . | cpio -o -H newc | gzip > "$K/rd.gz")

cp "$ROOT/kernel.config" "$K/.config"
"$L/scripts/config" --file "$K/.config" -e FB -d FB_SIMPLE -e DRM -e DRM_SIMPLEDRM -e DRM_FBDEV_EMULATION -e FRAMEBUFFER_CONSOLE \
  -e TOUCHSCREEN_FT8203 -e FRAMEBUFFER_CONSOLE_ROTATION -e CONFIGFS_FS -e USB_GADGET -e USB_CONFIGFS -e USB_CONFIGFS_ACM -d DRM_MSM
"$L/scripts/config" --file "$K/.config" -e BLK_DEV_INITRD --set-str INITRAMFS_SOURCE "$IR" \
  -e CMDLINE_FORCE --set-str CMDLINE "console=tty0 clk_ignore_unused pd_ignore_unused video=Unknown-1:panel_orientation=left_side_up loglevel=8 panic=5"
# этап 4: Wi-Fi через модем. Ядро собирается без модулей, поэтому всё =y
"$L/scripts/config" --file "$K/.config" \
  -e NET -e WIRELESS -e CFG80211 -e MAC80211 -e WLAN -e WLAN_VENDOR_ATH \
  -e ATH10K -e ATH10K_SNOC -e ATH10K_DEBUG \
  -e QCOM_SCM -e QCOM_MDT_LOADER -e QCOM_Q6V5_COMMON -e QCOM_Q6V5_PAS -e QCOM_SYSMON \
  -e REMOTEPROC -e QCOM_RPROC_COMMON -e QCOM_PIL_INFO \
  -e RPMSG -e RPMSG_QCOM_GLINK -e RPMSG_QCOM_GLINK_SMEM \
  -e QCOM_SMEM -e QCOM_SMP2P -e MAILBOX -e QCOM_APCS_IPC \
  -e QCOM_RMTFS_MEM -e QCOM_QMI_HELPERS -e QCOM_PDR_HELPERS -e QCOM_RPMPD \
  -e QRTR -e QRTR_SMD -e QRTR_TUN \
  -e FAT_FS -e VFAT_FS -e NLS_CODEPAGE_437 -e NLS_ISO8859_1 \
  -d QCOM_PD_MAPPER
make -C "$L" O="$K" ARCH=arm64 olddefconfig
for o in QCOM_Q6V5_PAS ATH10K_SNOC QRTR_SMD RPMSG_QCOM_GLINK_SMEM QCOM_SMP2P QCOM_RMTFS_MEM VFAT_FS; do
  grep -q "^CONFIG_$o=y" "$K/.config" || echo "ВНИМАНИЕ: CONFIG_$o не включился (нет зависимости в kernel.config?)" >&2
done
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
  --cmdline 'console=tty0 clk_ignore_unused pd_ignore_unused video=Unknown-1:panel_orientation=left_side_up loglevel=8' \
  -o "$ROOT/out/boot-xun-linux.img"
ls -lh "$ROOT/out/boot-xun-linux.img"

#!/usr/bin/env bash
# Debian trixie arm64 + GNOME в ext4-образ для userdata. Запускать на arm64 с sudo.
set -euxo pipefail
OUT="$PWD/out"; IMG="$OUT/debian-xun.img"; MNT="$OUT/rootfs"
mkdir -p "$OUT" "$MNT"
sudo apt-get update
sudo apt-get install -y debootstrap android-sdk-libsparse-utils e2fsprogs
truncate -s 8G "$IMG"
mkfs.ext4 -F -L debian "$IMG"
sudo mount -o loop "$IMG" "$MNT"
sudo debootstrap --arch=arm64 --variant=minbase \
  --include=systemd,systemd-sysv,udev,dbus,sudo,locales,kmod,iproute2,network-manager,openssh-server,nano,less,util-linux,e2fsprogs,fdisk,ca-certificates \
  trixie "$MNT" http://deb.debian.org/debian
echo xun | sudo tee "$MNT/etc/hostname"
echo '/dev/mmcblk0p91 / ext4 defaults 0 1' | sudo tee "$MNT/etc/fstab"
for d in dev dev/pts proc sys; do sudo mount --bind /$d "$MNT/$d"; done
sudo chroot "$MNT" /bin/bash -euxo pipefail -c '
export DEBIAN_FRONTEND=noninteractive
apt-get install -y gnome-core gdm3
useradd -m -s /bin/bash -G sudo user
echo "user:1234" | chpasswd
echo "root:1234" | chpasswd
systemctl set-default multi-user.target
systemctl enable serial-getty@ttyGS0.service
systemctl enable NetworkManager
apt-get clean
rm -rf /var/lib/apt/lists/*
'
for d in dev/pts dev proc sys; do sudo umount "$MNT/$d"; done
sudo umount "$MNT"
img2simg "$IMG" "$OUT/debian-xun.simg"
ls -lh "$OUT"

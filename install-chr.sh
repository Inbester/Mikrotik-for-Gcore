#!/bin/bash

read -sp "Enter new MikroTik password for user 'root': " MT_PASS
echo

ping -c 1 8.8.8.8 > /dev/null || { echo "No internet connection. Aborting."; exit 1; }

apt update && apt install -y unzip kpartx || { echo "Package installation failed"; exit 1; }

wget https://download.mikrotik.com/routeros/7.19.4/chr-7.19.4.img.zip -O chr.img.zip || exit 1

unzip -o chr.img.zip || exit 1
IMG_FILE=$(ls chr-7.19.4.img)

loopdev=$(losetup --find --show "$IMG_FILE") || { echo "Failed to setup loop device"; exit 1; }
kpartx -av "$loopdev" || { echo "kpartx failed"; losetup -d "$loopdev"; exit 1; }

sleep 2

PARTITION="/dev/mapper/$(basename "$loopdev")p1"
mkdir -p /mnt/chr
mount "$PARTITION" /mnt/chr || { echo "Failed to mount image partition"; kpartx -d "$loopdev"; losetup -d "$loopdev"; exit 1; }

ADDRESS=$(ip addr show enp3s0 | grep 'inet ' | grep -v 'inet6' | awk '{print $2}' | head -n 1)
GATEWAY=$(ip route list | grep default | awk '{print $3}')

cat <<EOF > /mnt/chr/rw/autorun.scr
/ip address add address=$ADDRESS interface=[/interface ethernet find where name=ether1]
/ip route add gateway=$GATEWAY
/ip service disable telnet
/user set 0 name=root password=$MT_PASS
EOF

umount /mnt/chr
kpartx -d "$loopdev"
losetup -d "$loopdev"

dd if="$IMG_FILE" bs=1024 of=/dev/sda conv=fsync status=progress || { echo "dd failed"; exit 1; }

sync
sleep 5
echo b > /proc/sysrq-trigger

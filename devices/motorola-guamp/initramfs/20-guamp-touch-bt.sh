#!/bin/sh
# guamp: the touch driver stays loaded when the installed system takes over
insmod /touch/himax.ko panel=hx83102d_hlt

# Bluetooth firmware: use the phone's own "bluetooth" partition (read only).
# Copied to /dev, which the installed system keeps.
(
	log=/dev/guamp-bt.log
	i=0; dev=
	while [ $i -lt 30 ] && [ -z "$dev" ]; do
		for u in /sys/class/block/*/uevent; do
			grep -qxE 'PARTNAME=bluetooth_b' "$u" && dev=/dev/$(sed -n 's/^DEVNAME=//p' "$u")
		done
		[ -n "$dev" ] || sleep 1
		i=$((i+1))
	done
	mkdir -p /dev/guamp-fw/qca /dev/guamp-bt
	# the filesystem type differs between Motorola builds: let mount detect it,
	# and try the other slot if this one is empty
	blkid "$dev"
	if ! mount -o ro "$dev" /dev/guamp-bt; then
		mount -t ext4 -o ro,noload "$dev" /dev/guamp-bt || {
			for u in /sys/class/block/*/uevent; do
				grep -qx 'PARTNAME=bluetooth_a' "$u" && dev=/dev/$(sed -n 's/^DEVNAME=//p' "$u")
			done
			blkid "$dev"
			mount -o ro "$dev" /dev/guamp-bt || exit 1
		}
	fi
	find /dev/guamp-bt -type f | while read -r f; do
		n=$(basename "$f" | tr 'A-Z' 'a-z')
		case "$n" in *.tlv|*nv*.*) cp "$f" "/dev/guamp-fw/qca/$n" ;; esac
	done
	umount /dev/guamp-bt
	ls /dev/guamp-fw/qca
) > /dev/guamp-bt.log 2>&1
printf /dev/guamp-fw > /sys/module/firmware_class/parameters/path

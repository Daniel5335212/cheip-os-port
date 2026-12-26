#!/bin/sh
# guamp Wi-Fi, part 1: point the kernel at the phone's own modem firmware
# (modem partition, mounted read only under /dev, which the system keeps).
(
	dev=
	i=0
	while [ $i -lt 30 ] && [ -z "$dev" ]; do
		for u in /sys/class/block/*/uevent; do
			grep -qx 'PARTNAME=modem_b' "$u" && dev=/dev/$(sed -n 's/^DEVNAME=//p' "$u")
		done
		[ -n "$dev" ] || sleep 1
		i=$((i+1))
	done
	m=/dev/guamp-modem
	fw=/dev/guamp-fw/qcom/sm6115/guamp
	ath=/dev/guamp-fw/ath10k/WCN3990/hw1.0
	mkdir -p $m $fw $ath
	mount -o ro "$dev" $m || { echo "modem partition: mount failed"; exit 1; }
	for f in $(find $m -iname 'modem.*' -o -iname 'adsp.*' -o -iname 'wlanmdsp.mbn'); do
		ln -sf "$f" "$fw/$(basename "$f" | tr 'A-Z' 'a-z')"
	done
	[ -e $fw/wlanmdsp.mbn ] || cp /wifi/wlanmdsp.mbn $fw/
	cp /wifi/firmware-5.bin $ath/
	board=$(find $m -iname 'bdwlan.bin' | head -n 1)
	if [ -n "$board" ]; then
		cp "$board" $ath/board.bin
		echo "board file: phone's own"
	else
		cp /wifi/board-2.bin $ath/
		echo "board file: linux-firmware"
	fi
	# GPU: the signed zap shader is on the modem partition too
	for f in $(find $m -iname 'a610_zap.*'); do
		ln -sf "$f" "$fw/$(basename "$f" | tr 'A-Z' 'a-z')"
	done
	[ -e /wifi/a630_sqe.fw ] && mkdir -p /dev/guamp-fw/qcom && cp /wifi/a630_sqe.fw /dev/guamp-fw/qcom/
	echo "gpu zap files: $(ls $fw/a610_zap.* 2>/dev/null | wc -l)"
	echo "adsp files: $(ls $fw/adsp.* 2>/dev/null | wc -l)"
	echo "modem files: $(ls $fw | wc -l)"
) > /dev/guamp-wifi-fw.log 2>&1

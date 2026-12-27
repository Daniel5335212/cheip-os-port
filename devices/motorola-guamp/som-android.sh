#!/bin/sh
# guamp: show how the phone's own Android routes the speaker. It reads the
# vendor logical partition inside "super", read-only; nothing is written to it.
super=
for d in /sys/class/block/mmcblk*p*; do
	grep -qx 'PARTNAME=super' "$d/uevent" 2>/dev/null && super=/dev/${d##*/}
done
[ -n "$super" ] || { echo "particao super nao encontrada"; exit 1; }

# "name offset size" of each vendor partition, from the LP metadata
lista=$(python3 -I - "$super" <<'PY'
import struct, sys
f = open(sys.argv[1], "rb")
f.seek(12288)
h = f.read(4096)
if struct.unpack_from("<I", h)[0] != 0x414C5030:
    sys.exit("metadados da super nao reconhecidos")
hsize = struct.unpack_from("<I", h, 8)[0]
po, pn, ps, eo, en, es = struct.unpack_from("<6I", h, 80)
f.seek(12288 + hsize)
t = f.read(struct.unpack_from("<I", h, 44)[0])
for i in range(pn):
    name, _, first, n, _ = struct.unpack_from("<36s4I", t, po + i * ps)
    name = name.rstrip(b"\0").decode()
    if not name.startswith("vendor") or n != 1:
        continue
    sectors, kind, start, _ = struct.unpack_from("<QIQI", t, eo + first * es)
    if kind == 0 and sectors:
        print(name, start * 512, sectors * 512)
PY
) || exit 1

m=/tmp/guamp-vendor
mkdir -p $m
echo "$lista" | sort -r | while read -r nome inicio tam; do
	o="ro,loop,offset=$inicio"
	mount -t ext4 -o "$o,noload" "$super" $m 2>/dev/null ||
		mount -t erofs -o "$o" "$super" $m 2>/dev/null || continue
	echo "== $nome"
	ls $m/etc | grep -iE 'mixer|audio_platform'
	for x in $m/etc/mixer_paths*.xml; do
		[ -f "$x" ] || continue
		echo "== ${x##*/}"
		# the paths named after the speaker, without the defaults
		awk '/<path name="[^"]*speaker[^"]*">/ {p=1} p {print} /<\/path>/ {p=0}' "$x" |
			head -n 40
	done
	umount $m
	break
done
echo "== fim"

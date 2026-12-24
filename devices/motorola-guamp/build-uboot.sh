#!/bin/sh
# U-Boot for guamp, as a boot image to try with `fastboot boot` (RAM only,
# nothing is written to the phone).
#   sh build-uboot.sh <output.img>
# Needs git, aarch64-linux-gnu-gcc, bison, flex, xxd, python3, libssl-dev,
# libgnutls28-dev, uuid-dev.
set -eu
D=$(cd "$(dirname "$0")" && pwd)
OUT=$(realpath -m "${1:-uboot-guamp.img}")
W=$(mktemp -d)
git clone -q https://github.com/u-boot/u-boot "$W/u-boot"
cd "$W/u-boot"
git checkout -q "${UBOOT_REF:-904d52b8cc8ae5e7983fc2a328a1fde200702c93}"
cp "$D/sm6115-motorola-guamp.dts" "$D/sm6115-motorola-guamp-abl-stubs.dtsi" \
	dts/upstream/src/arm64/qcom/
# google-pixel.config: text offset 0x80000, which newer Android bootloaders ask for
make O=out CROSS_COMPILE=aarch64-linux-gnu- qcom_defconfig qcom-phone.config google-pixel.config >/dev/null
make O=out CROSS_COMPILE=aarch64-linux-gnu- -j"$(nproc)" \
	DEVICE_TREE=qcom/sm6115-motorola-guamp >build.log 2>&1 || { tail -40 build.log; exit 1; }
# Android boot image, header v2, laid out like the LineageOS one the
# Motorola bootloader accepts: uncompressed Image, same os_version
python3 -I - out/u-boot-nodtb.bin out/dts/upstream/src/arm64/qcom/sm6115-motorola-guamp.dtb "$OUT" <<'PY'
import gzip, hashlib, struct, sys
kernel = open(sys.argv[1], "rb").read()
dtb = open(sys.argv[2], "rb").read()
ramdisk, page = gzip.compress(b"", mtime=0), 4096
cmdline = b"console=ttyMSM0,115200n8"
pad = lambda b: b + bytes(-len(b) % page)
sha = hashlib.sha1()
for part in (kernel, ramdisk, b"", b"", dtb):  # kernel, ramdisk, second, dtbo, dtb
    sha.update(part + struct.pack("<I", len(part)))
h = bytearray(page)
h[:8] = b"ANDROID!"
struct.pack_into("<10I", h, 8, len(kernel), 0x8000, len(ramdisk), 0x01000000,
                 0, 0, 0x100, page, 2, 0x220001ac)
h[64:64 + len(cmdline)] = cmdline
h[576:596] = sha.digest()
struct.pack_into("<IQI", h, 1632, 0, 0, 1660)
struct.pack_into("<IQ", h, 1648, len(dtb), 0x01f00000)
open(sys.argv[3], "wb").write(bytes(h) + pad(kernel) + pad(ramdisk) + pad(dtb))
PY
gzip -9 -n -c out/u-boot-nodtb.bin > "${OUT%.img}-nodtb.bin.gz"
cp out/dts/upstream/src/arm64/qcom/sm6115-motorola-guamp.dtb "${OUT%.img}.dtb"
echo "U-Boot $(git describe --always) -> $OUT"
git rev-parse HEAD

#!/bin/sh
# U-Boot for guamp, as a boot image to try with `fastboot boot` (RAM only,
# nothing is written to the phone).
#   sh build-uboot.sh <output.img> <LineageOS boot.img> [postmarketOS boot.img]
# With the third argument U-Boot also starts that Linux: kernel, initramfs and
# device tree go, as a FIT, in the ramdisk slot of the image.
# The Motorola bootloader rejects our device tree, so it is given the one from
# the LineageOS boot.img, and U-Boot uses ours, appended to its binary.
# Needs git, aarch64-linux-gnu-gcc, bison, flex, xxd, python3, libssl-dev,
# libgnutls28-dev, uuid-dev.
set -eu
D=$(cd "$(dirname "$0")" && pwd)
OUT=$(realpath -m "${1:-uboot-guamp.img}")
STOCK=$(realpath "${2:?give the LineageOS boot.img as second argument}")
PMOS=${3:+$(realpath "$3")}
W=$(mktemp -d)
git clone -q https://github.com/u-boot/u-boot "$W/u-boot"
cd "$W/u-boot"
git checkout -q "${UBOOT_REF:-904d52b8cc8ae5e7983fc2a328a1fde200702c93}"
cp "$D/sm6115-motorola-guamp.dts" "$D/sm6115-motorola-guamp-abl-stubs.dtsi" \
	dts/upstream/src/arm64/qcom/
if [ -n "$PMOS" ]; then
	sed -i \
		-e 's/^bootcmd=.*/bootcmd=run linuxboot; pause; run menucmd/' \
		-e 's/^bootmenu_0=.*/bootmenu_0=Boot Linux=run linuxboot; pause/' \
		board/qualcomm/qcom-phone.env
	# the bootloader leaves the ramdisk (our FIT) at prevbl_initrd_start_addr
	printf 'linuxboot=run pmosargs; bootm $prevbl_initrd_start_addr\n' \
		>>board/qualcomm/qcom-phone.env
	# GUAMP_TAG=name: show the name for 20 s before Linux, and put it in the
	# kernel command line, to tell test images apart
	if [ -n "${GUAMP_TAG:-}" ]; then
		sed -i "s/^bootcmd=.*/bootcmd=echo; echo ===== IMAGEM ${GUAMP_TAG} =====; echo; sleep 20; run linuxboot; pause; run menucmd/" \
			board/qualcomm/qcom-phone.env
	fi
	python3 -I - "$PMOS" board/qualcomm/qcom-phone.env "${GUAMP_TAG:-}" <<'PY'
import struct, sys
boot = open(sys.argv[1], "rb").read()
cmdline = (boot[64:576].split(b"\0")[0] + boot[608:1632].split(b"\0")[0]).decode()
assert "'" not in cmdline
open(sys.argv[2], "a").write(
    "pmosargs=setenv bootargs '%s PMOS_NO_OUTPUT_REDIRECT%s'\n"
    % (cmdline.strip(), " guamp_img=" + sys.argv[3] if sys.argv[3] else ""))
PY
fi
# menu entry to check that U-Boot sees the eMMC before flashing with it
sed -i 's/^bootmenu_7=.*/bootmenu_7=Show eMMC partitions=mmc list; part list mmc 0; pause/' \
	board/qualcomm/qcom-phone.env
# without a Linux to start, wait in the menu (USB fastboot, partitions)
[ -n "$PMOS" ] || sed -i 's/^bootcmd=.*/bootcmd=run menucmd/' board/qualcomm/qcom-phone.env
# google-pixel.config: text offset 0x80000, which newer Android bootloaders ask for
make O=out CROSS_COMPILE=aarch64-linux-gnu- qcom_defconfig qcom-phone.config google-pixel.config >/dev/null
# fastboot flashing of sparse images takes an 8 MiB buffer from the heap,
# which is 8 MiB in all by default
echo CONFIG_SYS_MALLOC_LEN=0x2000000 >>out/.config
make O=out CROSS_COMPILE=aarch64-linux-gnu- olddefconfig >/dev/null
make O=out CROSS_COMPILE=aarch64-linux-gnu- -j"$(nproc)" \
	DEVICE_TREE=qcom/sm6115-motorola-guamp >build.log 2>&1 || { tail -40 build.log; exit 1; }
# Android boot image, header v2, laid out like the LineageOS one the
# Motorola bootloader accepts: uncompressed Image, same os_version
python3 -I - out/u-boot.bin "$STOCK" "$OUT" "$PMOS" <<'PY'
import gzip, hashlib, struct, sys, time, zlib
kernel = open(sys.argv[1], "rb").read()
# the DTB section of the LineageOS boot image (header v2)
stock = open(sys.argv[2], "rb").read()
assert stock[:8] == b"ANDROID!" and struct.unpack_from("<I", stock, 40)[0] == 2
ks, _, rs, _, ss = struct.unpack_from("<5I", stock, 8)
psize = struct.unpack_from("<I", stock, 36)[0]
rdtbo = struct.unpack_from("<I", stock, 1632)[0]
start = psize + sum((n + psize - 1) // psize * psize for n in (ks, rs, ss, rdtbo))
dtb = stock[start:start + struct.unpack_from("<I", stock, 1648)[0]]
assert dtb[:4] == b"\xd0\x0d\xfe\xed"


def fit(path):
    """FIT with the kernel, initramfs and DTB of a postmarketOS boot.img."""
    boot = open(path, "rb").read()
    assert boot[:8] == b"ANDROID!" and struct.unpack_from("<I", boot, 40)[0] == 2
    ks, _, rs = struct.unpack_from("<3I", boot, 8)
    page = struct.unpack_from("<I", boot, 36)[0]
    kernel = boot[page:page + ks]
    initramfs = boot[page + (ks + page - 1) // page * page:][:rs]
    # the kernel is a gzip stream with the DTB appended after it
    z = zlib.decompressobj(31)
    z.decompress(kernel)
    kernel, tree = kernel[:ks - len(z.unused_data)], z.unused_data
    assert tree[:4] == b"\xd0\x0d\xfe\xed"
    body, strings = bytearray(), bytearray()

    def token(n, data=b""):
        body.extend(struct.pack(">I", n) + data + bytes(-len(data) % 4))

    def node(name, props, children=()):
        token(1, name.encode() + b"\0")
        for key, value in props.items():
            if isinstance(value, str):
                value = value.encode() + b"\0"
            elif isinstance(value, int):
                value = struct.pack(">I", value)
            token(3, struct.pack(">II", len(value), len(strings)) + value)
            strings.extend(key.encode() + b"\0")
        for child in children:
            node(*child)
        token(2)

    def image(name, data, kind, comp="none", **extra):
        return (name, dict(data=data, type=kind, arch="arm64",
                           compression=comp, **extra))

    # loaded well above the FIT itself, which sits near the bottom of RAM
    node("", {"description": "Cheip OS guamp", "timestamp": int(time.time()),
              "#address-cells": 1}, [
        ("images", {}, [
            image("kernel", kernel, "kernel", "gzip", os="linux",
                  load=0xa0000000, entry=0xa0000000),
            image("ramdisk", initramfs, "ramdisk", os="linux"),
            image("fdt", tree, "flat_dt")]),
        ("configurations", {"default": "conf"}, [
            ("conf", {"kernel": "kernel", "ramdisk": "ramdisk", "fdt": "fdt"})]),
    ])
    token(9)
    off = 40 + 16  # header, then an empty memory reservation map
    head = struct.pack(">10I", 0xd00dfeed, off + len(body) + len(strings), off,
                       off + len(body), 40, 17, 16, 0, len(strings), len(body))
    return head + bytes(16) + bytes(body) + bytes(strings)


page = 4096
ramdisk = fit(sys.argv[4]) if sys.argv[4] else gzip.compress(b"", mtime=0)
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

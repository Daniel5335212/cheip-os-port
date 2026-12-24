#!/bin/sh
# Builds what the Moto G9 Play needs besides the shared system: its device
# package and a kernel. The kernel is the gta4l (same SM6115) package at a
# pinned commit, plus the guamp device trees and two config switches.
#   build.sh <pmaports-dir> <repo-dir>
set -eu
A=$1; R=$2; D="$R/devices/motorola-guamp"
GTA4L_COMMIT=9d3a2bed6239c91bef5ae3b357cc2b8407b84e89
T=$(mktemp -d)
git clone -q https://github.com/limonabisi/pmaports-gta4l "$T/gta4l"
git -C "$T/gta4l" checkout -q "$GTA4L_COMMIT"

K="$A/device/testing/linux-motorola-guamp"
rm -rf "$K" "$A/device/testing/device-motorola-guamp"
cp -r "$T/gta4l/linux-postmarketos-qcom-sm6115" "$K"
cp -r "$D/device-motorola-guamp" "$A/device/testing/"
cp "$D"/sm6115-motorola-guamp*.dts* "$K/"

# same kernel, under our name, with the two DTS and the panel built in
python3 -I - "$K" <<'PY'
import glob, os, re, sys
k = sys.argv[1]
p = os.path.join(k, "APKBUILD")
s = open(p).read()
s = s.replace("pkgname=linux-postmarketos-qcom-sm6115", "pkgname=linux-motorola-guamp")
s = s.replace('_flavor="postmarketos-qcom-sm6115"', '_flavor="motorola-guamp"')
dts = ["sm6115-motorola-guamp.dts", "sm6115-motorola-guamp-holitech.dts",
       "sm6115-motorola-guamp-abl-stubs.dtsi"]
s = s.replace('\t$_config\n', '\t$_config\n' + "".join(f"\t{d}\n" for d in dts), 1)
s = s.replace('cp "$srcdir/$_config" .config', '''cp "$srcdir/$_config" .config
	cp "$srcdir/sm6115-motorola-guamp-abl-stubs.dtsi" arch/arm64/boot/dts/qcom/
	for d in sm6115-motorola-guamp sm6115-motorola-guamp-holitech; do
		cp "$srcdir/$d.dts" arch/arm64/boot/dts/qcom/
		echo "dtb-\\$(CONFIG_ARCH_QCOM) += $d.dtb" >> arch/arm64/boot/dts/qcom/Makefile
	done''')
open(p, "w").write(s)
cfg = glob.glob(os.path.join(k, "config-*"))[0]
c = open(cfg).read()
for opt in ("DRM_PANEL_HIMAX_HX83102", "DRM_SIMPLEDRM"):
    c, n = re.subn(rf"# CONFIG_{opt} is not set", f"CONFIG_{opt}=y", c)
    assert n == 1, opt
c = c.replace("CONFIG_FB_SIMPLE=y", "# CONFIG_FB_SIMPLE is not set")
open(cfg, "w").write(c)
os.rename(cfg, os.path.join(k, "config-motorola-guamp.aarch64"))
PY
rm -rf "$T"
pmbootstrap config device motorola-guamp
# GitHub sometimes answers "429 Too Many Requests" to the kernel download
for wait in 60 180 420 0; do
	pmbootstrap checksum linux-motorola-guamp && break
	[ "$wait" != 0 ] || exit 1
	sleep "$wait"
done
pmbootstrap checksum device-motorola-guamp
pmbootstrap -y build --arch aarch64 linux-motorola-guamp device-motorola-guamp

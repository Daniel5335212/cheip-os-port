#!/bin/sh
# guamp: speaker test with the state of the amplifier and of the I2S pins.
# Run as root. Plays two tones; before the second one it turns on the output
# drivers of the pins (as the phone's original system does). Nothing is stored:
# a reboot undoes it.
modprobe i2c-dev 2>/dev/null
amixer -qc 0 cset name='PRI_MI2S_RX Audio Mixer MultiMedia1' on

pins() {
	python3 - "$1" <<'PY'
import mmap, os, sys
f = os.open("/dev/mem", os.O_RDWR | os.O_SYNC)
for p in (6, 7, 8):
    m = mmap.mmap(f, 4096, offset=0xa7c0000 + p * 4096)
    r = memoryview(m).cast("I")
    if sys.argv[1] == "ligar":
        r[0] = r[0] | 0x200  # output enable
    print("pino", p, hex(r[0]))
PY
}

tom() {
	speaker-test -D plughw:0,0 -c 2 -r 48000 -t sine -l 1 >/dev/null 2>&1 &
	sleep 1
}

echo "== APITO 1"
tom
head -n 14 /sys/kernel/debug/regmap/0-0034/registers | tr '\n' ' '; echo
pins ver
wait
echo "== APITO 2"
tom
pins ligar
wait
echo "== mensagens"
dmesg | grep -iE 'guamp-amp|q6afe|q6asm|q6routing|ASoC' | tail -n 6

#!/bin/sh
# guamp: does the amplifier make any noise from data we put on the wire by
# hand? While the DSP keeps the I2S clocks running, gpio8 and then gpio9 are
# taken as plain outputs and toggled at random. The amplifier's own data
# output is turned off meanwhile, so that two chips never drive one wire.
# Everything is put back at the end. Run as root.
modprobe i2c-dev 2>/dev/null
amixer -qc 0 cset name='PRI_MI2S_RX Audio Mixer MultiMedia1' on

cat > /tmp/chiado.py <<'PY'
import fcntl, mmap, os, random, subprocess, time

i2c = os.open("/dev/i2c-0", os.O_RDWR)
fcntl.ioctl(i2c, 0x0706, 0x34)  # I2C_SLAVE_FORCE


def reg(r, val=None):
    if val is None:
        os.write(i2c, bytes([r]))
        return int.from_bytes(os.read(i2c, 2), "big")
    os.write(i2c, bytes([r]) + val.to_bytes(2, "big"))


mem = os.open("/dev/mem", os.O_RDWR | os.O_SYNC)


def pin(n):
    m = mmap.mmap(mem, 4096, offset=0xa7c0000 + n * 4096)
    return memoryview(m).cast("I")


old_tx = reg(0x07)
try:
    for n in (8, 9):
        print("== CHIADO no gpio%d" % n, flush=True)
        tone = subprocess.Popen(
            "speaker-test -D plughw:0,0 -c 2 -r 48000 -t sine -l 1",
            shell=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        time.sleep(1.5)
        reg(0x07, old_tx & ~1)
        r = pin(n)
        cfg, val = r[0], r[1]
        r[0] = (cfg & ~0x3c) | 0x200  # function gpio, output enable
        print("amplificador: estado %04x" % reg(0x01), flush=True)
        end = time.monotonic() + 2.5
        while time.monotonic() < end:
            stop = time.monotonic() + 0.001  # 1 ms of noise, 1 ms of silence
            while time.monotonic() < stop:
                r[1] = random.getrandbits(1) << 1
            r[1] = 0
            time.sleep(0.001)
        r[1] = val
        r[0] = cfg
        tone.wait()
        time.sleep(1)
finally:
    reg(0x07, old_tx)
    print("== fim")
PY
python3 -I /tmp/chiado.py

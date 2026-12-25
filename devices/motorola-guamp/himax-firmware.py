#!/usr/bin/env python3
"""Prepare Motorola's hlt_Himax_firmware.bin for the himax-hx83102e-spi driver.

    python3 himax-firmware.py hlt_Himax_firmware.bin Himax_firmware.bin

The HX83102D image has three "code overlay" parts that the vendor driver loads
on top of the main code, and that the Linux driver does not know about. This
puts the normal-mode overlay into the main code, drops the three entries from
the partition table and fixes the checksum of the main code. The firmware
itself is Motorola/Himax property and is not in this repository.
"""
import struct
import sys

TABLE, OVERLAY_RAM, MAIN_RAM = 0x10000, 0x20007800, 0x20000000


def crc(data):
    """CRC-32C over little endian words, no final inversion, as the chip does."""
    c = 0xFFFFFFFF
    for (word,) in struct.iter_unpack("<I", data):
        c ^= word
        for _ in range(32):
            c = (c >> 1) ^ (0x82F63B78 if c & 1 else 0)
    return c


def main(src, dst):
    fw = bytearray(open(src, "rb").read())
    count = fw[TABLE + 12]
    parts = [struct.unpack_from("<3I", fw, TABLE + 16 * i) for i in range(count)]
    ram, length, start = parts[0]
    assert ram == MAIN_RAM and crc(fw[start:start + length]) == 0
    first = next(i for i, p in enumerate(parts) if p[0] == OVERLAY_RAM)
    assert first == count - 3, "unexpected partition table"
    # in table order: factory test, gesture, normal mode
    _, size, offset = parts[first + 2]
    at = start + OVERLAY_RAM - MAIN_RAM
    assert at + size == start + length
    fw[at:at + size] = fw[offset:offset + size]
    end = start + length - 4
    struct.pack_into("<I", fw, end, crc(fw[start:end]))
    assert crc(fw[start:start + length]) == 0
    fw[TABLE + 12] = first
    open(dst, "wb").write(fw)


if __name__ == "__main__":
    main(*sys.argv[1:])

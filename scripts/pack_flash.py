# KianV Angstroem
# Copyright (c) 2026 Hirosh Dabui
# SPDX-License-Identifier: Apache-2.0

"""Pack the 8 MiB Tiny Tapeout QSPI NOR image."""
import argparse
from pathlib import Path
import struct

parser = argparse.ArgumentParser(description=__doc__)
for field in ("output", "firmware", "dtb", "kernel", "rootfs", "boot"):
    parser.add_argument(field, type=Path)
args = parser.parse_args()
base = 0x700000
flash = bytearray(b"\xff" * 0x800000)


def place(name, start, end, blob):
    size = len(blob)
    if not 0 < size <= end - start:
        parser.error(f"{name}: {size} bytes outside slot of {end-start} bytes")
    flash[start:start+size] = blob
    print(f"{start:06x}  {name:8} {size:8} bytes   spare {end-start-size:8}")
    return (size + 3) & ~3


firmware_size = place("firmware", base+0x1000, base+0x10000, args.firmware.read_bytes())
dtb = place("dtb", base+0x10000, base+0x20000, args.dtb.read_bytes())
boot = args.boot.read_bytes()
if not boot or len(boot) % 4:
    raise SystemExit("Boot code must contain whole RV32 instructions")
place("boot", base+0x20000, base+0x21000, boot)
kernel = place("kernel", 0, 0x400000, args.kernel.read_bytes())
place("rootfs", 0x400000, base, args.rootfs.read_bytes())
place("header", base, base+0x1000, struct.pack("<4I", 0x5641494b, firmware_size, dtb, kernel))
args.output.write_bytes(flash)

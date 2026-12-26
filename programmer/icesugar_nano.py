# KianV Angstroem
# Copyright (c) 2026 Hirosh Dabui
# SPDX-License-Identifier: Apache-2.0

"""Program the iCESugar-nano configuration NOR and the TT memory PMOD."""
import argparse
import fcntl
import os
from pathlib import Path
import subprocess
import sys
import time

import serial

import host

BITSTREAM_SIZE = 32220
BRIDGE_BAUD = 562500
CONSOLE_BAUD = 115200


def identify(port=None):
    devices = []
    for path in Path("/sys/bus/usb/devices").glob("*"):
        try:
            if ((path / "idVendor").read_text().strip(),
                (path / "idProduct").read_text().strip()) == ("1d50", "602b"):
                devices.append(path.resolve(strict=True))
        except FileNotFoundError:
            continue
    host.check(len(devices) == 1, "Connect exactly one iCELink USB device")
    usb = devices[0]
    ports = [Path("/dev") / tty.name for tty in Path("/sys/class/tty").glob("ttyACM*")
             if usb in tty.resolve().parents]
    host.check(len(ports) == 1, "Cannot identify the iCELink CDC UART")
    uart = ports[0]
    if port:
        host.check(port.resolve(strict=True) == uart, f"{port} does not belong to this iCELink")
    return ((usb / "busnum").read_text().strip(), (usb / "devnum").read_text().strip(), uart)


def icesprog(device, *options):
    host.check(identify(device[2]) == device, "USB enumeration changed")
    result = subprocess.run(["icesprog", *options], stdout=subprocess.PIPE,
                            stderr=subprocess.STDOUT, text=True, timeout=180)
    with (host.BUILD / "icesprog.log").open("a") as log:
        log.write(result.stdout)
    host.check(result.returncode == 0, result.stdout[-500:])
    return result.stdout


def reset(device):
    icesprog(device, "-g", "PB1", "-m", "out")
    icesprog(device, "-g", "PB1", "-w", "0")
    try:
        time.sleep(0.1)
    finally:
        icesprog(device, "-g", "PB1", "-w", "1")


def program(device, bitstream, *, verify_flash=False):
    icesprog(device, "-w", "-o", "0", str(bitstream))
    if verify_flash:
        readback = host.BUILD / "config-verify.bin"
        readback.unlink(missing_ok=True)
        icesprog(device, "-r", "-o", "0", "-l", str(BITSTREAM_SIZE), str(readback))
        host.verify(bitstream.read_bytes(), readback.read_bytes())
    print(f"Configured {bitstream}", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--uart", type=Path, help="override the detected iCELink CDC device")
    parser.add_argument("--detect-uart", action="store_true")
    parser.add_argument("--verify", action="store_true", help="read back and verify both NOR images")
    parser.add_argument("--bridge", required=True, type=Path)
    parser.add_argument("bitstream", nargs="?", type=Path)
    parser.add_argument("image", nargs="?", type=Path)
    args = parser.parse_args()
    device = identify(args.uart)
    if args.detect_uart:
        print(device[2])
        return
    if args.bitstream is None or args.image is None:
        parser.error("provide both the FPGA bitstream and PMOD image")

    for path in (args.bridge, args.bitstream):
        host.check(path.stat().st_size == BITSTREAM_SIZE, f"Unexpected LP1K bitstream size in {path}")
    image = args.image.read_bytes()
    host.check(len(image) == host.SIZE, "Expected exactly 8 MiB for the PMOD image")

    os.umask(0o077)
    host.BUILD = args.bridge.parent / "hardware"
    host.BUILD.mkdir(parents=True, exist_ok=True)
    with (host.BUILD / "lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        port = str(device[2])
        with serial.Serial(port, CONSOLE_BAUD, timeout=0, exclusive=True) as uart:
            probe = icesprog(device, "-p")
            host.check("board: [iCESugar-Nano]" in probe, "Expected a MuseLab iCESugar-nano")
            host.check("[36MHz]" in icesprog(device, "-c", "3"), "Could not select 36 MHz")
            uart.baudrate = BRIDGE_BAUD
            program(device, args.bridge, verify_flash=args.verify)
            reset(device)
            host.Flash(uart.fileno()).update(image, verify_flash=args.verify)
            uart.baudrate = CONSOLE_BAUD
            program(device, args.bitstream, verify_flash=args.verify)
            uart.reset_input_buffer()
            with (host.BUILD / "linux.log").open("wb") as log:
                reset(device)
                host.verify_linux(uart.fileno(), log)
        bootlog = (host.BUILD / "linux.log").read_bytes()
        host.check(b"Linux version 7.4.0" in bootlog and b"/16384K available" in bootlog,
                   "Missing expected Linux banner or 16 MiB PSRAM")
        print("PASS iCESugar-nano Linux boot and BusyBox command", flush=True)


if __name__ == "__main__":
    try:
        main()
    except (OSError, RuntimeError, subprocess.SubprocessError) as error:
        sys.exit(f"Stopped: {error}")

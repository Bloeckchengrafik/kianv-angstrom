# KianV Angstroem
# Copyright (c) 2026 Hirosh Dabui
# SPDX-License-Identifier: Apache-2.0

"""Linux host for the iCEstick configuration flash and the TT memory PMOD."""
import argparse
import contextlib
import fcntl
import hashlib
import os
from pathlib import Path
import re
import select
import struct
import subprocess
import sys
import termios
import time
import tty

BUILD = Path("build/hardware")
SIZE = 8 << 20
SECTOR = 4096
PAGE = 256
BRIDGE = Path("build/programmer/bridge.bin")

def check(ok, message):
    if not ok:
        raise RuntimeError(message)

def digest(data):
    return hashlib.sha256(data).hexdigest()

def identify(port=None):
    port = Path(port).resolve().name if port else None
    candidates = []
    for path in Path("/sys/bus/usb/devices").glob("*"):
        try:
            descriptor = tuple((path / field).read_text().strip() for field in
                               ("idVendor", "idProduct", "manufacturer", "product"))
        except FileNotFoundError:
            continue
        if descriptor != ("0403", "6010", "FTDI", "Dual RS232-HS"):
            continue
        if not port or path.name + ":1.1" in (Path("/sys/class/tty") / port).resolve().parts:
            candidates.append(path)
    check(len(candidates) == 1, f"Expected one FTDI Dual RS232-HS, found {candidates}")
    path = candidates[0]
    bus, dev = (int((path / field).read_text()) for field in ("busnum", "devnum"))
    ports = [p.name for p in Path("/sys/class/tty").glob("ttyUSB*")
             if path.name + ":1.1" in p.resolve().parts]
    check(len(ports) == 1, f"Cannot locate channel B of {path.name}")
    return f"d:{bus:03d}/{dev:03d}", "/dev/" + ports[0]

def iceprog(device, *args):
    check(identify(device[1]) == device, "USB enumeration changed")
    result = subprocess.run(["iceprog", "-d", device[0], *args], stdout=subprocess.PIPE,
                            stderr=subprocess.STDOUT, timeout=60)
    with (BUILD / "iceprog.log").open("ab") as log:
        log.write(result.stdout)
    check(result.returncode == 0, result.stdout[-500:].decode(errors="replace"))
    return result.stdout

def probe_board(device):
    probe = iceprog(device, "-t")
    signature = b"0x20 0xBA 0x16"
    if signature not in probe:
        probe = iceprog(device, "-s", "-t")
    if signature not in probe:
        line = next((s for s in probe.splitlines() if s.startswith(b"flash ID:")), b"no ID")
        raise RuntimeError(f"iCEstick configuration NOR expected 20 BA 16, got {line.decode()}")

def program(device, image, *, verify_flash=False):
    check(image.stat().st_size == 32220, f"Unexpected HX1K bitstream size in {image}")
    options = () if verify_flash else ("-X",)
    result = iceprog(device, *options, image)
    if verify_flash:
        check(b"VERIFY OK" in result, "Configuration verify failed")
    check(b"cdone: high" in result.split(b"VERIFY OK")[-1], "CDONE failed")
    print(f"Configured {image}", flush=True)

@contextlib.contextmanager
def uart(device, speed):
    fd = os.open(device[1], os.O_RDWR | os.O_NONBLOCK | os.O_NOCTTY)
    old = termios.tcgetattr(fd)
    serial = None
    try:
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        tty.setraw(fd)
        settings = termios.tcgetattr(fd)
        settings[4] = settings[5] = speed
        termios.tcsetattr(fd, termios.TCSANOW, settings)
        try:
            flags = bytearray(128)
            fcntl.ioctl(fd, termios.TIOCGSERIAL, flags)
            original = bytes(flags)
            struct.pack_into("I", flags, 16, struct.unpack_from("I", flags, 16)[0] | 0x2000)
            fcntl.ioctl(fd, termios.TIOCSSERIAL, flags)
            serial = original
        except OSError:
            print("Keeping the default UART latency", file=sys.stderr)
        termios.tcflush(fd, termios.TCIOFLUSH)
        yield fd
    finally:
        try:
            if serial:
                fcntl.ioctl(fd, termios.TIOCSSERIAL, serial)
            termios.tcsetattr(fd, termios.TCSANOW, old)
        finally:
            os.close(fd)

def receive(fd, count, timeout):
    deadline = time.monotonic() + timeout
    data = bytearray()
    while len(data) < count:
        remaining = max(0, deadline - time.monotonic())
        if not select.select([fd], [], [], remaining)[0]:
            raise TimeoutError(f"UART received {len(data)}/{count} bytes")
        chunk = os.read(fd, count - len(data))
        check(chunk, "UART disconnected")
        data.extend(chunk)
    return bytes(data)

def send(fd, data):
    while data:
        if not select.select([], [fd], [], 1)[1]:
            raise TimeoutError("UART write timeout")
        data = data[os.write(fd, data):]

def bridge_exchange(fd, payload, length=0):
    send(fd, struct.pack("<2sHH", b"KV", len(payload), length) + payload)
    reply = receive(fd, length + 1, 1)
    check(reply[-1] == 0x5a, "Invalid UART ACK")
    return reply[:-1]

def bridge_sync(fd):
    time.sleep(0.13)
    termios.tcflush(fd, termios.TCIOFLUSH)
    send(fd, b"KV" + bytes(4))
    check(receive(fd, 5, 1) == b"KV01Z", "Missing programmer signature")

class Flash:
    def __init__(self, fd):
        self.fd = fd
        bridge_sync(fd)
        self.transfer(b"\xff")
        self.transfer(b"\xab")
        time.sleep(0.001)
        chip = self.transfer(b"\x9f", 3)
        check(chip == self.transfer(b"\x9f", 3), "Inconsistent JEDEC ID")
        print(f"JEDEC {chip.hex()}", flush=True)
        check(chip.hex() in ("ef4017", "ef7017", "ef4018", "ef7018"),
              "Unknown flash, expected a Winbond W25Q64/128JV")
        self.capacity = 1 << chip[2]
        print(f"Physical NOR {self.capacity >> 20} MiB, using lower 8 MiB", flush=True)
        self.wait()
        print("SR1/SR2/SR3", [self.transfer(bytes([op]), 1).hex() for op in (5, 53, 21)],
              flush=True)

    def transfer(self, payload, length=0):
        return bridge_exchange(self.fd, payload, length)

    def wait(self):
        deadline = time.monotonic() + 3
        while self.transfer(b"\x05", 1)[0] & 1:
            if time.monotonic() > deadline:
                raise TimeoutError("NOR BUSY")
            time.sleep(0.001)

    def read(self, offset, length):
        check(0 <= offset < SIZE and 0 < length <= SIZE - offset, "Read outside window")
        result = bytearray()
        while len(result) < length:
            addr = (offset + len(result)).to_bytes(3, "big")
            result.extend(self.transfer(b"\x03" + addr, min(32768, length-len(result))))
        return bytes(result)

    def modify(self, command):
        self.transfer(b"\x06")
        check(self.transfer(b"\x05", 1)[0] & 2, "NOR write enable failed")
        self.transfer(command)
        self.wait()
        check(not self.transfer(b"\x05", 1)[0] & 2, "NOR command rejected")

    def erase(self, addr):
        check(0 <= addr < SIZE and addr % SECTOR == 0, "Invalid erase address")
        self.modify(b"\x20" + addr.to_bytes(3, "big"))

    def page(self, addr, data):
        check(0 <= addr < SIZE and 0 < len(data) <= PAGE - addr % PAGE,
              "Invalid program address or page crossing")
        self.modify(b"\x02" + addr.to_bytes(3, "big") + data)

    def update(self, image, *, verify_flash=False):
        check(len(image) == SIZE, "Expected exactly 8 MiB")
        old = self.read(0, SIZE)
        status = self.transfer(b"\x05", 1)[0]
        sr2 = self.transfer(b"\x35", 1)[0]
        check(not (status & 0x7c or sr2 & 0x40), "NOR protected, refusing to unlock")
        if not (sr2 & 2):
            self.modify(bytes([0x31, sr2 | 2]))
            check(self.transfer(b"\x35", 1)[0] == sr2 | 2, "Quad enable failed")

        erased = pages = dirty = 0
        blank = b"\xff" * SECTOR
        for base in range(0, SIZE, SECTOR):
            before = old[base:base+SECTOR]
            after = image[base:base+SECTOR]
            if before == after:
                continue
            dirty += 1
            if before != blank:
                self.erase(base)
                erased += 1
            for pos in range(0, SECTOR, PAGE):
                data = after[pos:pos+PAGE]
                if data != blank[:PAGE]:
                    self.page(base+pos, data)
                    pages += 1
            if dirty % 64 == 0:
                print(f"{base:06x}  {dirty} changed sectors, {pages} pages", flush=True)
        print(f"{erased} sector erases, {pages} page programs.", flush=True)
        if verify_flash:
            print("Reading back 8 MiB.", flush=True)
            final = self.read(0, SIZE)
            verify(image, final)
            print(f"Verified all {SIZE} bytes, SHA256 {digest(final)}", flush=True)

def verify(expected, actual, base=0):
    check(len(actual) == len(expected), "Short readback")
    if expected != actual:
        i = next(i for i, (a, b) in enumerate(zip(expected, actual)) if a != b)
        raise RuntimeError(f"Mismatch at 0x{base+i:06x}, expected {expected[i]:02x}, got {actual[i]:02x}")

def capture(fd, logfile, timeout, marker, fail=None):
    deadline = time.monotonic() + timeout
    tail = b""
    while time.monotonic() < deadline:
        if not select.select([fd], [], [], 0.1)[0]:
            continue
        chunk = os.read(fd, 4096)
        check(chunk, "UART disconnected")
        logfile.write(chunk)
        logfile.flush()
        sys.stdout.buffer.write(chunk)
        sys.stdout.buffer.flush()
        # Keep the readiness banner through the ANSI artwork before the prompt.
        tail = (tail + chunk)[-65536:]
        if fail and fail.search(tail):
            raise RuntimeError(f"Device failure, see {logfile.name}")
        if match := marker.search(tail):
            return match
    raise TimeoutError(f"UART timeout, see {logfile.name}")

def shell_input(fd, log, command, panic):
    for value in command:
        byte = bytes([value])
        send(fd, byte)
        capture(fd, log, 10, re.compile(re.escape(byte)), panic)

def shell_line(fd, log, command, panic):
    shell_input(fd, log, command, panic)
    send(fd, b"\r")

def verify_linux(fd, log):
    panic = re.compile(rb"Kernel panic|Oops:|Unable to handle kernel")
    prompt = rb"BusyBox (?:ROMFS|initramfs) ready.*?# "
    capture(fd, log, 150, re.compile(prompt, re.S), panic)
    shell_line(fd, log, b"echo V$((6*7))Z", panic)
    capture(fd, log, 25, re.compile(rb"\nV42Z\r*\n.*?# ", re.S), panic)
    shell_line(fd, log, b"cat /proc/cpuinfo", panic)
    capture(fd, log, 25, re.compile(rb"\nmmu[ \t]*:[ \t]*sv32\r*\n.*?# ", re.S), panic)

def boot(device, bitstream, *, verify_flash=False):
    with uart(device, termios.B115200) as fd, (BUILD / "linux.log").open("wb") as log:
        program(device, bitstream, verify_flash=verify_flash)
        verify_linux(fd, log)
    data = (BUILD / "linux.log").read_bytes()
    check(b"Linux version 7.4.0" in data, "Missing Linux 7.4 banner")
    check(re.search(rb"Memory: \d+K/16384K available", data), "Linux did not recognize both RAM banks")
    print("PASS Linux 7.4 boot and BusyBox command", flush=True)

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--uart", help="FTDI channel B device for this iCEstick")
    parser.add_argument("--detect-uart", action="store_true")
    parser.add_argument("--verify", action="store_true", help="read back and verify both NOR images")
    parser.add_argument("bitstream", type=Path, nargs="?")
    parser.add_argument("image", type=Path, nargs="?")
    args = parser.parse_args()
    device = identify(args.uart)
    if args.detect_uart:
        print(device[1])
        return
    if args.bitstream is None or args.image is None:
        parser.error("provide both the FPGA bitstream and PMOD image")
    image = args.image.read_bytes()
    check(args.bitstream.stat().st_size == 32220 and len(image) == SIZE, "Unexpected image size")
    os.umask(0o077)
    BUILD.mkdir(parents=True, exist_ok=True)
    with (BUILD / "lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        print("iCEstick", *device, flush=True)
        os.close(os.open(device[1], os.O_RDWR | os.O_NONBLOCK | os.O_NOCTTY))
        probe_board(device)
        program(device, BRIDGE, verify_flash=args.verify)
        with uart(device, termios.B3000000) as fd:
            Flash(fd).update(image, verify_flash=args.verify)
        boot(device, args.bitstream, verify_flash=args.verify)

if __name__ == "__main__":
    try:
        main()
    except (OSError, RuntimeError, subprocess.SubprocessError) as error:
        sys.exit(f"Stopped: {error}")

# Build and runtime

## Build and flash

Run from the [checkout](../README.md#quick-start). The Nix flake pins the
toolchain. The build downloads Linux 7.4 and Buildroot 2025.02.12.

| Board | Build | FPGA bitstream | PMOD image | Boot log |
| --- | --- | --- | --- | --- |
| iCEstick | `./build.sh icestick` | `build/icestick.bin` | `build/pmod-nor.bin` | `build/hardware/linux.log` |
| iCESugar-nano | `./build.sh icesugar-nano` | `build/icesugar-nano/soc.bin` | `build/icesugar-nano/pmod-nor.bin` | `build/icesugar-nano/hardware/linux.log` |

`flash` builds missing outputs, programs both NOR devices and checks the
BusyBox prompt and Sv32. It reads the PMOD once to find changed sectors.
`VERIFY=1` enables post-write readback of both NOR devices.
`./build.sh clean` removes `build/`, including downloads.

```sh
./build.sh flash                             # iCEstick
./build.sh BOARD=icesugar-nano flash         # Nano
sha256sum -c SHA256SUMS                      # reference iCEstick bitstream
```

Close serial clients before flashing. Use `UART=/dev/ttyUSB5` or
`UART=/dev/ttyACM0` to select the board by serial port. A stable
`/dev/serial/by-id/` path also works. If USB access fails, check access to
the USB programmer and the tty. After a Nano power cycle, restore
[36 MHz and reset the FPGA](../boards/icesugar-nano/README.md#build-and-flash).

### Build options

| Option | Effect |
| --- | --- |
| `VERIFY=1` | Enable flash readback verification. Default is off. |
| `JOBS=8` | Limit build parallelism. |
| `PNR_SEED=274` | Override the nextpnr seed. The Nano default is 9. |
| `TCC=1` | TinyCC plus its SquashFS runtime. Image under `tcc/` in the board's output directory. |
| `MICROPYTHON=1` | MicroPython Unix minimal port. Image under `micropython/` in the board's output directory. |
| `--system` | Use host tools. Set `CROSS` for the RV32 ILP32-capable GNU toolchain if needed. |

Select one optional image per build. The Nix FHS fallback on hosts without
`/usr/bin/file` requires unprivileged user namespaces.

For `--system`, use the [Buildroot host prerequisites](https://buildroot.org/downloads/manual/manual.html#requirement)
plus the RV32-capable GNU toolchain, LLD, Yosys, nextpnr-ice40, IceStorm,
DTC, genromfs, Python 3 and tio. Nano programming also needs icesprog
and pySerial. TinyCC needs mksquashfs with Zstandard support.

## Connect with tio

115200 baud, 8N1. Select FTDI channel B on the iCEstick or the iCELink CDC tty
on the Nano. Replace the example device with the port on your host.

```sh
ls -l /dev/serial/by-id/
tio -b 115200 -m INLCRNL -o 30 /dev/ttyUSB5  # iCEstick
tio -b 115200 -m INLCRNL -o 30 /dev/ttyACM0  # Nano
```

`-o 30` paces outgoing characters at 30 ms per byte. Ctrl-T, then Q exits tio.

## Storage

The PMOD holds the read-only ROMFS root. `/tmp` is tmpfs. Persistent `/data`
uses JFFS2 on the **onboard configuration NOR**. Supported devices expose
3 MiB on the iCEstick (N25Q032) and 1 MiB on the Nano (W25Q16).

The default and TinyCC images try to mount it at boot. The MicroPython image
skips that mount. Check for an MTD partition named `data` before mounting:

```sh
cat /proc/mtd
mount -t jffs2 mtd:data /data
```

If `data` is absent, use `/tmp`. A whole-chip erase of the configuration NOR
erases persistent data.

## TinyCC

Flash with `./build.sh TCC=1 flash`. Add `BOARD=icesugar-nano` for the Nano.
Run on the FPGA:

```sh
cd /tmp
cat > hello.c <<'C'
#include <stdio.h>
int main(void) {
    puts("Hello from KianV");
    return 0;
}
C
tcc -o hello hello.c
./hello
```

## MicroPython

Flash with `./build.sh MICROPYTHON=1 flash`. Add `BOARD=icesugar-nano` for the
Nano. Run `micropython -c 'print(sum(range(10)))'` for a smoke test or
`micropython` for the REPL.

[MicroPython demo photo](../assets/icestick-micropython.webp)

## SLIP and XMODEM

The kernel enables SLIP. This export lacks the SLIP setup tools used in the
[development demo](../assets/icestick-slip-tcc.webp). IP and DNS over UART in
that demo require the separate host and target setup.

For XMODEM receive, run `rx /tmp/file` on the FPGA. Use a host sender that
paces bytes to match the polled UART and keep `kernel.sysrq` disabled during
the binary transfer. Check the received file against the source afterward.

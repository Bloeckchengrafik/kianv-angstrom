# iCESugar-nano

iCE40LP1K-CM36. iCELink supplies 36 MHz on D1 and a CDC UART at
115200 baud, 8N1. Linux timebase is 562,500 Hz. See [the board profile](profile.h).

## PMOD connection

Use the 2×6 header opposite USB-C. With USB power disconnected, align the
square pin-1 pads. The table uses standard PMOD numbering. The Nano
schematic numbers the second row in reverse.

| PMOD pin | CM36 | Signal |
| --- | --- | --- |
| 1 | B4 | NOR CS# |
| 2 | B5 | DQ0 |
| 3 | E1 | DQ1 |
| 4 | B1 | SCLK |
| 5, 11 | | GND |
| 6, 12 | | 3.3 V |
| 7 | C6 | DQ2 |
| 8 | E3 | DQ3 |
| 9 | C2 | PSRAM A CS# |
| 10 | A1 | PSRAM B CS# |

[MuseLab schematic and constraints](https://github.com/wuxx/icesugar-nano/tree/3953814)

## Build and flash

```sh
./build.sh BOARD=icesugar-nano flash
./build.sh BOARD=icesugar-nano console
```

Connect one Nano and free its CDC UART before flashing. The flash target
sets 36 MHz. After a USB power cycle iCELink returns to 12 MHz. With a single
Nano attached, restore the clock and pulse FPGA reset from the Nix shell:

```sh
icesprog -c 3
icesprog -g PB1 -m out
icesprog -g PB1 -w 0
icesprog -g PB1 -w 1
```

[Artifacts and boot log](../../docs/build-and-runtime.md#build-and-flash) ·
[Onboard W25Q16 and persistent storage](../../docs/build-and-runtime.md#storage)

## Clock and validation

The stock iCELink firmware offers 8, 12, 36 and 72 MHz. Custom MCU firmware
could provide intermediate clocks. Each clock needs a matching FPGA build
and timer timebase. The 72 MHz experiment failed timing and did not boot.

The 36 MHz build routes at 39.77 MHz. The export flasher programmed both
NOR devices on hardware and booted Linux 7.4 with 16 MiB PSRAM. The boot
test passed a BusyBox shell command and confirmed Sv32 in `/proc/cpuinfo`.

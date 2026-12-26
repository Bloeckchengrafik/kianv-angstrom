# iCEstick

iCE40HX1K-TQ144 at 60 MHz. Connect the [Tiny Tapeout QSPI PMOD](https://github.com/mole99/qspi-pmod)
to J2 with USB disconnected. With the component side up, USB left and IrDA
right, J2 pin 1 is at lower right. Match pin 1, 3.3 V and GND. On PMODs
with links, connect all three CS links and leave the CK capacitor link open.

| J2 pin | FPGA pin | Signal |
| --- | --- | --- |
| 1 | 78 | NOR CS# |
| 2 | 79 | DQ0 |
| 3 | 80 | DQ1 |
| 4 | 81 | SCLK |
| 5, 11 | | GND |
| 6, 12 | | 3.3 V |
| 7 | 87 | DQ2 |
| 8 | 88 | DQ3 |
| 9 | 90 | PSRAM A CS# |
| 10 | 91 | PSRAM B CS# |

The tested PMOD had two 8 MiB PSRAM banks and a Winbond NOR (`EF 70 18`).
FTDI channel A programs the onboard N25Q032. Channel B carries the console
and PMOD programming traffic.

[Quick start](../../README.md#quick-start) ·
[iCEstick schematic](https://www.latticesemi.com/api/document/download?id=50701) ·
[PMOD schematic](https://github.com/mole99/qspi-pmod/blob/250aee2c4e/qspi-pmod.pdf)

## Board profile

[`profile.h`](profile.h) feeds RTL, firmware, linker scripts and DTB. Linux
timebase is the system clock divided by 64. The top owns PLL, reset and pads.
The SoC owns the address map.

Use nonoverlapping bases aligned to 32 bytes for UART, 8 bytes per timer
register, 16 MiB for PSRAM and 8 MiB for NOR. The two timer registers need
distinct offsets in the low 16 bits. Machine-mode control is at `0x03000000`.

The first MiB of the RAM window reads from NOR in S/U mode. The read-only
ROMFS is at NOR offsets 4–7 MiB (end exclusive). Reset starts at
`NOR_BASE + 0x720000` and traps enter at `RAM_BASE + 0x40`.

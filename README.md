# KianV Ångström

![KianV Ångström banner](assets/kianv-angstrom-logo.webp)

**Mainline Linux with Sv32 on a 1,280-logic-cell FPGA.** 16 MiB PSRAM,
kernel XIP from NOR and a BusyBox ROMFS. [▶ iCEstick video](https://youtu.be/VPFyeO7gJL4)
· [Quick start](#quick-start) · [Build and runtime guide](docs/build-and-runtime.md)

![Ångström block diagram showing the CPU, Sv32, cache, UART, timer and shared QSPI controller](assets/kianv-angstrom-architecture.svg)

## Quick start

On x86-64 Linux, use Git and [Nix](https://nixos.org/download/). With USB power
disconnected, align pin 1 of the [Tiny Tapeout QSPI PMOD](https://github.com/mole99/qspi-pmod)
with [iCEstick J2](boards/icestick/README.md) or the
[Nano's 2×6 connector opposite USB-C](boards/icesugar-nano/README.md#pmod-connection).

```sh
git clone https://github.com/splinedrive/kianv-angstrom.git
cd kianv-angstrom
```

Connect USB and release the UART before flashing. Flash builds the images,
writes both NOR devices and checks the Linux boot. Open the console separately.

| Board | Flash | Console |
| --- | --- | --- |
| iCEstick | `./build.sh flash` | `./build.sh console` |
| iCESugar-nano | `./build.sh BOARD=icesugar-nano flash` | `./build.sh BOARD=icesugar-nano console` |

Flash overwrites the images without backups or post-write readback by default.
Add `VERIFY=1` to the flash command to read back and verify both NOR images.

At the BusyBox prompt, run `uname -a` and `cat /proc/cpuinfo` to check RV32
and Sv32. For direct UART access, see [tio](docs/build-and-runtime.md#connect-with-tio).

## Architecture

Multicycle RV32I with a 1-, 2-, 4-, 8-, 16- or 32-bit datapath. Both board
profiles use 8 bits. Machine-mode firmware provides SBI, walks Sv32 page
tables and emulates RV32M and RV32A.

| Board | Clock | Logic cells | BRAMs | Routed Fmax |
| --- | ---: | ---: | ---: | ---: |
| [Lattice iCEstick](boards/icestick/README.md) | 60 MHz | 1,266 / 1,280 | 14 / 16 | 62.52 MHz |
| [MuseLab iCESugar-nano](boards/icesugar-nano/README.md) | 36 MHz | 1,261 / 1,280 | 14 / 16 | 39.77 MHz |

The iCEstick build uses 1,120 LUT4s.

## On hardware

The demo runs Linux 7.4, [released on December 20, 2026](https://lkml.iu.edu/2612.2/11916.html).

| ▶ iCEstick video demo | iCESugar-nano |
| --- | --- |
| <a href="https://youtu.be/VPFyeO7gJL4"><img src="assets/icestick-linux-boot.webp" width="300" alt="Watch Linux running on the iCEstick"></a> | <img src="assets/icesugar-nano-linux.webp" width="300" alt="iCESugar-nano booting Linux with the Tiny Tapeout QSPI PMOD"> |
| [▶ Watch on YouTube](https://youtu.be/VPFyeO7gJL4) | |

## Licensing

[Project license](LICENSE) · [Third-party components and binary distribution](LICENSING.md)

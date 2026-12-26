# Licensing

| Component | License and provenance |
| --- | --- |
| Ångström RTL, board files, firmware, tools and build code | Apache-2.0. See the [license](LICENSE) and [notice](NOTICE). |
| QSPI controller | Apache-2.0. Adapted from Hirosh Dabui's Tiny Tapeout Sv32 [`kianv_smem.v` at `b70b138`](https://github.com/splinedrive/kianv-sv32-tt-linux-soc/blob/b70b138ef0f2f7792149edd3832a70782b0b1627/src/kianv_smem.v). The PMOD hardware has its own license. |
| Linux 7.4, NOR driver and kernel patches | GPL-2.0-only. See the kernel's `COPYING` and per-file notices. |
| Buildroot 2025.02.12 | GPL-2.0-or-later. Target packages retain their own terms. |
| BusyBox 1.37.0 | GPL-2.0-only. The pinned Buildroot recipe also lists bzip2-1.0.4 for bundled decompression code. |
| musl 1.2.5 and GCC runtime | MIT for musl, with component notices. GCC Runtime Library Exception where applicable. |
| Toolchain headers | Linux UAPI per-file terms and syscall exception. musl compatibility headers retain their BSD, public-domain or CC0 notices. |
| TinyCC RV32 | [LGPL 2.1 COPYING](licenses/LGPL-2.1.txt) and per-file notices. The optional SquashFS includes Buildroot headers, musl and GCC runtime. |
| MicroPython 1.28.0 | [MIT and component notices](licenses/MicroPython.txt). The static binary uses the Buildroot musl and GCC runtime. |

## Distributing PMOD images

Provide the matching kernel, Buildroot, userspace and runtime sources,
notices, configs, patches and build scripts with the image as required.

```sh
./build.sh legal-info
./build.sh TCC=1 legal-info          # TinyCC image
./build.sh MICROPYTHON=1 legal-info  # MicroPython image
```

Review `build/rootfs/legal-info/`. Add the Linux and Buildroot archives and
the GCC sources and notices used by the build. The Nix kernel build uses
RV32IA libgcc from Debian `gcc-riscv64-unknown-elf`
`12.2.0-14+deb12u1+11+b2`. For a system build, record the archive selected
by the cross compiler or passed through `KIANV_RV32_LIBGCC`.

[Buildroot legal-info](https://buildroot.org/downloads/manual/manual.html#legal-info) ·
[BusyBox licensing](https://busybox.net/license.html) ·
[Debian source references](https://packages.debian.org/bookworm/gcc-riscv64-unknown-elf)

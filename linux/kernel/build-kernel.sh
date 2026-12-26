#!/usr/bin/env bash
# KianV Angstroem
# Copyright (c) 2026 Hirosh Dabui
# SPDX-License-Identifier: Apache-2.0

set -euo pipefail

archive=$1
cross=$2
jobs=$3
output=$4
extra_config=${5:-}
build_dir=$(dirname "$output")
source_dir="$PWD/$build_dir/linux-7.4"
config_dir="$PWD/linux/kernel"
kernel_config="$config_dir/kernel.config"
arch=rv32ia_zicsr_zifencei
runtime=${KIANV_RV32_LIBGCC:-}
if [[ -z "$runtime" ]]; then
    runtime=$("${cross}gcc" -march=rv32ia -mabi=ilp32 -print-libgcc-file-name)
fi
test -s "$runtime"

if [[ ! -d "$source_dir" ]]; then
    mkdir -p "$build_dir"
    tar -xf "$archive" -C "$build_dir"
fi
files=(drivers/mtd/maps/physmap-core.c drivers/mtd/devices/Makefile
       drivers/tty/hvc/hvc_console.c kernel/Kconfig.hz)
tar -xf "$archive" -C "$build_dir" "${files[@]/#/linux-7.4/}"
for name in hvc-poll hz30; do
    patch -d "$source_dir" -p1 < "$config_dir/$name.patch"
done
cp "$config_dir/kianv-config-nor.c" "$source_dir/drivers/mtd/devices/"
printf '\nobj-y += kianv-config-nor.o\n' >> "$source_dir/drivers/mtd/devices/Makefile"

export LC_ALL=C TZ=UTC SOURCE_DATE_EPOCH=0
export KBUILD_BUILD_TIMESTAMP='Thu Jan  1 00:00:00 UTC 1970'
export KBUILD_BUILD_USER=kianv KBUILD_BUILD_HOST=ice40 KBUILD_BUILD_VERSION=1
export KCFLAGS='-D_ASM_RISCV_RUNTIME_CONST_H -include asm-generic/runtime-const.h'
options=(ARCH=riscv CROSS_COMPILE="$cross" LD=ld.lld riscv-march-y="$arch"
         KBUILD_VMLINUX_LIBS="$runtime")
required=(MMU ARCH_RV32I HZ_30 HVC_RISCV_SBI MTD_ROM MTD_OF_PARTS ROMFS_FS JFFS2_FS SYSCTL)
if [[ -n "$extra_config" ]]; then
    kernel_config="$PWD/$build_dir/kernel.config"
    cat "$config_dir/kernel.config" "$extra_config" > "$kernel_config"
    required+=(BLK_DEV_LOOP SQUASHFS SQUASHFS_ZSTD SQUASHFS_FILE_DIRECT)
fi
make -C "$source_dir" "${options[@]}" KCONFIG_ALLCONFIG="$kernel_config" allnoconfig
for option in "${required[@]}"; do
    grep -qx "CONFIG_${option}=y" "$source_dir/.config"
done
make -C "$source_dir" "${options[@]}" -j"$jobs" Image
cp "$source_dir/arch/riscv/boot/Image" "$output"

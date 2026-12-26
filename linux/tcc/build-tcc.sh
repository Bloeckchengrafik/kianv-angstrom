#!/usr/bin/env bash
# KianV Angstroem
# Copyright (c) 2026 Hirosh Dabui
# SPDX-License-Identifier: Apache-2.0

set -euo pipefail

archive=$1
buildroot=$(realpath "$2")
output=$3
jobs=$4
config=$(dirname "$(realpath "$0")")
cross=$buildroot/host/bin/riscv32-buildroot-linux-musl-
sysroot=$("${cross}gcc" -print-sysroot)
libgcc=$("${cross}gcc" -print-libgcc-file-name)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
src=$work/src
runtime=$work/runtime
root=$work/root
mkdir -p "$src" "$runtime/include" "$runtime/lib/kianv" "$root"
tar -xf "$archive" -C "$src" --strip-components=1
patch -d "$src" -p1 < "$config/tcc-rv32.patch"
patch -d "$src" -p1 < "$config/tcc-buildroot.patch"
(cd "$src" && sh ./configure --config-bcheck=no --config-backtrace=no --config-predefs=no)

cp -a "$buildroot/target/." "$root/"
cp -a "$config/../rootfs/overlay/." "$root/"
mkdir -p "$root/data" "$root/usr/lib/tcc/runtime"
"${cross}gcc" -Os -static -ffunction-sections -fdata-sections -Wl,--gc-sections \
    -mcmodel=medany -fno-stack-protector -ffile-prefix-map="$src"=. \
    -DONE_SOURCE=1 -DTCC_TARGET_RISCV32 -DTCC_RISCV_ilp32 \
    -DCONFIG_TCC_BCHECK=0 -DCONFIG_TCC_BACKTRACE=0 \
    '-DCONFIG_TCCDIR="/usr/lib/tcc/runtime"' '-DCONFIG_TCC_CRTPREFIX="{B}"' \
    '-DCONFIG_TCC_SYSINCLUDEPATHS="{B}/include"' '-DCONFIG_TCC_LIBPATHS="{B}"' \
    "$src/tcc.c" -o "$root/usr/lib/tcc/tcc"
"${cross}strip" "$root/usr/lib/tcc/tcc"

# The compiler runtime carries the musl headers, not the full Linux UAPI SDK.
awk -F, '$1 == "musl" && sub("^\\./usr/include/", "", $2) { print $2 }' \
    "$buildroot/build/packages-file-list-staging.txt" > "$work/headers"
test -s "$work/headers"
tar -C "$sysroot/usr/include" -cf - -T "$work/headers" |
    tar -C "$runtime/include" -xf -
cp -a "$src/include/." "$runtime/include/"
for file in crt1.o crti.o crtn.o libc.a; do
    cp "$("${cross}gcc" -print-file-name="$file")" "$runtime/"
done
cp "$libgcc" "$runtime/lib/kianv/libgcc.a"
"${cross}strip" -D --strip-debug "$runtime/libc.a" "$runtime/lib/kianv/libgcc.a"
env -u SOURCE_DATE_EPOCH mksquashfs "$runtime" "$root/usr/lib/tcc/runtime.squashfs" \
    -comp zstd -b 65536 -noappend -no-xattrs -all-root -mkfs-time 0 -all-time 0 \
    -processors "$jobs" -no-progress
install -Dm755 "$config/tcc-wrapper" "$root/bin/tcc"
genromfs -d "$root" -x THIS_IS_NOT_YOUR_ROOT_FILESYSTEM -V KianV -f "$output"

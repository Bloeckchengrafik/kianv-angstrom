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
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
src=$work/src
root=$work/root

mkdir -p "$src" "$root"
tar -xf "$archive" -C "$src" --strip-components=1
patch -d "$src" -p1 < "$config/stdout-interrupt.patch"
LC_ALL=C SOURCE_DATE_EPOCH=0 make -C "$src/ports/unix" -j"$jobs" VARIANT=minimal CROSS_COMPILE="$cross" \
    CFLAGS_EXTRA="-DMICROPY_EMIT_RV32=0 -ffile-prefix-map=$src=." LDFLAGS_EXTRA="-static"
binary=$src/ports/unix/build-minimal/micropython
"${cross}strip" "$binary"

cp -a "$buildroot/target/." "$root/"
cp -a "$config/../overlay/." "$root/"
install -Dm755 "$binary" "$root/usr/bin/micropython"
mkdir -p "$root/data"
touch "$root/etc/kianv-fast-boot"
genromfs -d "$root" -x THIS_IS_NOT_YOUR_ROOT_FILESYSTEM -V KianV -f "$output"

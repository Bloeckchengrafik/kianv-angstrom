#!/bin/sh
# KianV Angstroem
# Copyright (c) 2026 Hirosh Dabui
# SPDX-License-Identifier: Apache-2.0

set -eu
cd -- "$(dirname -- "$0")"

case ${1-} in
    -h|--help)
        printf '%s\n' 'Usage: ./build.sh [--system] [make arguments]' \
            'Without arguments, build the release using the pinned Nix tools.' \
            'Select icestick or icesugar-nano as a build target.' \
            'Use BOARD=icesugar-nano with flash or console to select the Nano.' \
            'Use --system to build with the tools in your PATH.'
        exit 0
        ;;
    --system)
        shift
        exec make -j"${JOBS:-$(getconf _NPROCESSORS_ONLN)}" "$@"
        ;;
esac

if ! command -v nix >/dev/null 2>&1; then
    printf '%s\n' 'Install Nix for the pinned build, or use ./build.sh --system with the tools listed in docs/build-and-runtime.md.' >&2
    exit 1
fi

set -- make -j"${JOBS:-$(getconf _NPROCESSORS_ONLN)}" "$@"

if [ -x /usr/bin/file ]; then
    exec nix --extra-experimental-features 'nix-command flakes' develop . -c "$@"
fi

exec nix --extra-experimental-features 'nix-command flakes' run . -- "$@"

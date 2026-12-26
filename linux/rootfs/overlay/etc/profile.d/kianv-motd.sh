# KianV Angstroem
# Copyright (c) 2026 Hirosh Dabui
# SPDX-License-Identifier: Apache-2.0

if [ -n "${PS1:-}" ] && [ -t 1 ] && [ -r /etc/motd ]; then
    cat /etc/motd
fi

/*
 * KianV Angstroem
 * Copyright (c) 2026 Hirosh Dabui
 * SPDX-License-Identifier: Apache-2.0
 */

#include "profile.h"

OUTPUT_ARCH(riscv)
ENTRY(_start)
SECTIONS {
    . = KIANV_BOARD_NOR_BASE + 0x00720000;
    .text : { *(.text*) }
    ASSERT(SIZEOF(.text) <= 0x1000, "NOR reset code exceeds its slot")
}

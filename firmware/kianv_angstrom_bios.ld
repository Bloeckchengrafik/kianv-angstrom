/*
 * KianV Angstroem
 * Copyright (c) 2026 Hirosh Dabui
 * SPDX-License-Identifier: Apache-2.0
 */

#include "profile.h"

OUTPUT_ARCH(riscv)
ENTRY(_start)
SECTIONS {
    . = KIANV_BOARD_RAM_BASE;
    .text : { *(.text.entry) *(.text*) }
    .rodata : { *(.rodata*) *(.srodata*) }
    . = ALIGN(0x1000);
    .data : { *(.data*) *(.sdata*) }
    .bss (NOLOAD) : {
        . = ALIGN(4);
        __bss_start = .;
        *(.bss*) *(.sbss*) *(COMMON)
        . = ALIGN(4);
        __bss_end = .;
    }
    ASSERT(trap_vector == KIANV_BOARD_RAM_BASE + 0x40, "Incorrect machine vector")
    ASSERT(__bss_end <= KIANV_BOARD_RAM_BASE + 0xc000, "Firmware overlaps machine stack")
}

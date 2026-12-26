// KianV Angstroem
// Copyright (c) 2026 Hirosh Dabui
// SPDX-License-Identifier: Apache-2.0

#include "kianv_angstrom_abi.h"
#include "kianv_angstrom_sv32.h"

    .section .text
    .globl _start
_start:
    li s0, KIANV_BOARD_NOR_BASE + 0x00700000
    lw t0, 0(s0)
    li t1, 0x5641494b
    bne t0, t1, .Lbad_image

    li a0, 0x1000
    li a1, PSRAM_BASE
    lw a2, 4(s0)
    li a3, 0xf000
    jal .Lcopy_slot
    li a0, 0x10000
    li a1, LINUX_DTB_ADDRESS
    lw a2, 8(s0)
    li a3, 0x10000
    jal .Lcopy_slot

    lw a2, 12(s0)
    li t0, SV32_RAM_BASE - PSRAM_BASE
    bgeu t0, a2, .Lenter_firmware
    sub a2, a2, t0
    li a0, -0x600000
    li a1, SV32_RAM_BASE
    li a3, 0x300000
    jal .Lcopy_slot
.Lenter_firmware:
    fence.i
    li t0, PSRAM_BASE
    jr t0

.Lcopy_slot:
    beqz a2, .Lbad_image
    bltu a3, a2, .Lbad_image
    andi t0, a2, 3
    bnez t0, .Lbad_image
    add a0, s0, a0
.Lcopy_word:
    lw t0, 0(a0)
    sw t0, 0(a1)
    addi a0, a0, 4
    addi a1, a1, 4
    addi a2, a2, -4
    bnez a2, .Lcopy_word
    ret
.Lbad_image:
    j .Lbad_image

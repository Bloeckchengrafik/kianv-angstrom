// KianV Angstroem
// Copyright (c) 2026 Hirosh Dabui
// SPDX-License-Identifier: Apache-2.0

#include "kianv_angstrom_abi.h"

    .section .text.entry, "ax"
    .globl _start
_start:

    li sp, PSRAM_BASE + 0x10000
    la t0, __bss_start
    la t1, __bss_end
.Lclear_bss:
    bgeu t0, t1, .Lenter_supervisor
    sw zero, 0(t0)
    addi t0, t0, 4
    j .Lclear_bss
.Lenter_supervisor:
    call machine_init
    // The private M-mode bank retains these pointers across mret.
    la gp, supervisor_state
    li tp, MACHINE_CONTROL_BASE
    mv x30, a0
    mret

    .org 0x40
    .globl trap_vector
trap_vector:
#include "kianv_angstrom_trap_fast.S"
.Ltrap_slow:
    mv a0, x30
    mv a1, x31
    call handle_trap
    mv x30, a0
    mret

    .section .text
    .globl read_su_gpr
read_su_gpr:
    la t0, .Lread_su_gpr_table
    slli a0, a0, SU_GPR_SLOT_SHIFT
    add t0, t0, a0
    jr t0
.Lread_su_gpr_table:
    .set regnum, SU_GPR_CSR_BASE
    .rept 32
    csrr a0, regnum
    ret
    .set regnum, regnum + 1
    .endr

    .globl write_su_gpr
write_su_gpr:
    la t0, .Lwrite_su_gpr_table
    slli a0, a0, SU_GPR_SLOT_SHIFT
    add t0, t0, a0
    jr t0
.Lwrite_su_gpr_table:
    .set regnum, SU_GPR_CSR_BASE
    .rept 32
    csrw regnum, a1
    ret
    .set regnum, regnum + 1
    .endr

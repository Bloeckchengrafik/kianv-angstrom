// KianV Angstroem
// Copyright (c) 2026 Hirosh Dabui
// SPDX-License-Identifier: Apache-2.0

#pragma once

#include "kianv_angstrom_riscv.h"
#include "profile.h"

#define MACHINE_CONTROL_BASE         0x03000000
#define MACHINE_TRAP_CAUSE_OFFSET    0
#define MACHINE_LR_VALID_OFFSET      4
#define MACHINE_FLAGS_OFFSET         0
#define MACHINE_TLB_VPN_OFFSET       4
#define MACHINE_TLB_ENTRY_OFFSET     8
#define MACHINE_REBOOT_OFFSET       12
#define MACHINE_TRANSLATE            (1 << 0)
#define MACHINE_TIMER_IRQ_ENABLE     (1 << 1)
#define MACHINE_TLB_FLUSH            (1 << 2)
#define MACHINE_LR_RESERVE           (1 << 3)
#define MACHINE_LR_CANCEL            (1 << 4)
#define MACHINE_LR_VALID             (1 << 0)

#define MACHINE_TLB_FETCH_MISS       16
#define MACHINE_TLB_STORE_MISS       18
#define MACHINE_TIMER_TRAP           23
#define MACHINE_IRQ_VECTOR_MASK      0x1f
#define TLB_X                        (1 << 0)
#define TLB_R                        PTE_R
#define TLB_W                        PTE_W
#define TLB_MEGA                     (1 << 3)

#define SU_GPR_CSR_BASE         0x7c0
#define SU_GPR_SLOT_SHIFT       3
#define GPR_X0                       0
#define GPR_A0                       10
#define GPR_A1                       11
#define GPR_A2                       12
#define GPR_A6                       16
#define GPR_A7                       17

#define PSRAM_BASE                   KIANV_BOARD_RAM_BASE
#define LINUX_DTB_ADDRESS            (PSRAM_BASE + 0x00ff0000)
#define MTIME_ADDRESS                KIANV_BOARD_MTIME_BASE
#define MTIMECMP_ADDRESS             KIANV_BOARD_MTIMECMP_BASE
#define UART_BASE                    KIANV_BOARD_UART_BASE
#define UART_DATA_OFFSET             0
#define UART_LSR_OFFSET              20
#define CONFIG_SPI_OFFSET            24
#define UART_LSR_DR                  (1 << 0)
#define UART_LSR_THRE                (1 << 5)
#define UART_LSR_SPI_MISO_BIT        7

#define SUPERVISOR_USER_OFFSET       0
#define SUPERVISOR_STATUS_OFFSET     4
#define SUPERVISOR_IE_OFFSET         8
#define SUPERVISOR_TVEC_OFFSET      16
#define SUPERVISOR_SCRATCH_OFFSET   20
#define SUPERVISOR_EPC_OFFSET       24
#define SUPERVISOR_CAUSE_OFFSET     28
#define SUPERVISOR_TVAL_OFFSET      32
#define SUPERVISOR_SATP_OFFSET      36

#ifndef __ASSEMBLER__
enum {
    TIMER_LOW_WORD = 0, TIMER_HIGH_WORD = 1
};

#define MMIO(address) ((volatile unsigned *)(address))
#define MACHINE_CONTROL(offset) (*MMIO(MACHINE_CONTROL_BASE + (offset)))
#define MACHINE_MTIME    MMIO(MTIME_ADDRESS)
#define MACHINE_MTIMECMP MMIO(MTIMECMP_ADDRESS)

static inline __attribute__((always_inline)) unsigned read_su_gpr(unsigned reg)
{
    register unsigned a0 __asm__("a0") = reg;
    __asm__ volatile ("jal ra,read_su_gpr" : "+r" (a0) : : "t0", "ra");
    return a0;
}

static inline __attribute__((always_inline)) void write_su_gpr(unsigned reg, unsigned value)
{
    register unsigned a0 __asm__("a0") = reg;
    register unsigned a1 __asm__("a1") = value;
    __asm__ volatile ("jal ra,write_su_gpr" : "+r" (a0) : "r" (a1) : "t0", "ra");
}
#endif

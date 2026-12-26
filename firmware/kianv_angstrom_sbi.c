// KianV Angstroem
// Copyright (c) 2026 Hirosh Dabui
// SPDX-License-Identifier: Apache-2.0

#include "kianv_angstrom_sbi.h"
#include "kianv_angstrom_abi.h"
#include "kianv_angstrom_config_nor.h"

#define UART_DATA (*MMIO(UART_BASE + UART_DATA_OFFSET))
#define UART_LSR  (*MMIO(UART_BASE + UART_LSR_OFFSET))

void sbi_console_putchar(unsigned byte)
{
    while (!(UART_LSR & UART_LSR_THRE)) {}
    UART_DATA = byte & 0xff;
}

void sbi_dispatch_ecall(void)
{
    enum {
        SBI_EXT_LEGACY_SET_TIMER = 0,
        SBI_EXT_BASE = 0x10, SBI_EXT_TIME = 0x54494d45, SBI_EXT_SRST = 0x53525354,
        SBI_TIME_SET_TIMER = 0, SBI_SRST_SYSTEM_RESET = 0,
        SBI_BASE_GET_SPEC_VERSION = 0, SBI_BASE_GET_IMPL_ID = 1,
        SBI_BASE_GET_IMPL_VERSION = 2, SBI_BASE_PROBE_EXTENSION = 3,
        SBI_BASE_GET_MARCHID = 5, SBI_BASE_GET_MIMPID = 6,
        SBI_RESET_TYPE_COLD_REBOOT = 1, SBI_RESET_TYPE_WARM_REBOOT = 2,
        SBI_RESET_REASON_SYSTEM_FAILURE = 1,
        SBI_ERR_NOT_SUPPORTED = -2, SBI_ERR_INVALID_PARAM = -3,
        SBI_SPEC_VERSION = 3,
        KIANV_SBI_IMPL_ID = 0x4b56, KIANV_SBI_IMPL_VERSION = 1, KIANV_MARCHID = 0x38
    };
    unsigned eid = read_su_gpr(GPR_A7), fid = read_su_gpr(GPR_A6);
    unsigned arg = read_su_gpr(GPR_A0);
    unsigned error = 0, value = 0;

    if (eid == SBI_EXT_LEGACY_SET_TIMER ||
        (eid == SBI_EXT_TIME && fid == SBI_TIME_SET_TIMER)) {
        MACHINE_MTIMECMP[TIMER_LOW_WORD] = ~0u;
        MACHINE_MTIMECMP[TIMER_HIGH_WORD] = read_su_gpr(GPR_A1);
        MACHINE_MTIMECMP[TIMER_LOW_WORD] = arg;
    } else if (eid == SBI_EXT_LEGACY_CONSOLE_PUTCHAR) {
        sbi_console_putchar(arg);
    } else if (eid == SBI_EXT_LEGACY_CONSOLE_GETCHAR) {
        error = UART_LSR & UART_LSR_DR ? UART_DATA : ~0u;
    } else if (eid == SBI_EXT_SRST && fid == SBI_SRST_SYSTEM_RESET) {
        if ((arg == SBI_RESET_TYPE_COLD_REBOOT || arg == SBI_RESET_TYPE_WARM_REBOOT) &&
            read_su_gpr(GPR_A1) <= SBI_RESET_REASON_SYSTEM_FAILURE) {
            MACHINE_CONTROL(MACHINE_REBOOT_OFFSET) = 1;
            __builtin_unreachable();
        }
        error = arg > SBI_RESET_TYPE_WARM_REBOOT ||
                read_su_gpr(GPR_A1) > SBI_RESET_REASON_SYSTEM_FAILURE
                ? SBI_ERR_INVALID_PARAM : SBI_ERR_NOT_SUPPORTED;
    } else if (eid == SBI_CONFIG_NOR) {
        error = config_nor(fid, arg, read_su_gpr(GPR_A1), read_su_gpr(GPR_A2), &value);
    } else if (eid == SBI_EXT_BASE && fid <= SBI_BASE_GET_MIMPID) {
        if (fid == SBI_BASE_GET_SPEC_VERSION) value = SBI_SPEC_VERSION;
        if (fid == SBI_BASE_GET_IMPL_ID) value = KIANV_SBI_IMPL_ID;
        if (fid == SBI_BASE_GET_IMPL_VERSION) value = KIANV_SBI_IMPL_VERSION;
        if (fid == SBI_BASE_PROBE_EXTENSION)
            value = arg == SBI_EXT_BASE || arg == SBI_EXT_TIME ||
                    arg <= SBI_EXT_LEGACY_CONSOLE_GETCHAR || arg == SBI_EXT_SRST;
        if (fid == SBI_BASE_PROBE_EXTENSION && arg == SBI_CONFIG_NOR) value = 1;
        if (fid == SBI_BASE_GET_MARCHID) value = KIANV_MARCHID;
    } else {
        error = SBI_ERR_NOT_SUPPORTED;
    }
    write_su_gpr(GPR_A0, error);
    if (eid > SBI_EXT_LEGACY_CONSOLE_GETCHAR)
        write_su_gpr(GPR_A1, value);
}

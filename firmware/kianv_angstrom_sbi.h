// KianV Angstroem
// Copyright (c) 2026 Hirosh Dabui
// SPDX-License-Identifier: Apache-2.0

#pragma once

#define SBI_EXT_LEGACY_CONSOLE_PUTCHAR 1
#define SBI_EXT_LEGACY_CONSOLE_GETCHAR 2

#ifndef __ASSEMBLER__
void sbi_console_putchar(unsigned byte);
void sbi_dispatch_ecall(void);
#endif

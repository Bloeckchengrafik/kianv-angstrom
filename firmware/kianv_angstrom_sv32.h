// KianV Angstroem
// Copyright (c) 2026 Hirosh Dabui
// SPDX-License-Identifier: Apache-2.0

#pragma once

#include "profile.h"

#define SV32_RAM_BASE (KIANV_BOARD_RAM_BASE + 0x00100000)
#define SV32_RAM_END  (KIANV_BOARD_RAM_BASE + 0x01000000)

#define SV32_FETCH 0
#define SV32_LOAD  1
#define SV32_STORE 2

#ifndef __ASSEMBLER__
unsigned sv32_walk(unsigned satp, unsigned sstatus, unsigned user, unsigned va,
                   unsigned access_type, unsigned *translation);
#endif

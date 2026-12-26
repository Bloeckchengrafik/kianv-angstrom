// KianV Angstroem
// Copyright (c) 2026 Hirosh Dabui
// SPDX-License-Identifier: Apache-2.0

#pragma once

#define SBI_CONFIG_NOR 0x094b5601u

int config_nor(unsigned fid, unsigned offset, unsigned pa, unsigned length,
               unsigned *value);

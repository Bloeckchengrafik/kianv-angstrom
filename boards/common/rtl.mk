# KianV Angstroem
# Copyright (c) 2026 Hirosh Dabui
# SPDX-License-Identifier: Apache-2.0

RAM := rtl/memory/sram_1r1w.sv
CPU_COMMON := $(RAM) rtl/kianv_angstrom_pkg.sv rtl/cpu/alu.sv rtl/cpu/instruction_decoder.sv rtl/cpu/immediate_extend.sv rtl/cpu/register_file.sv
CPU := rtl/mmu/sv32_tlb.sv $(CPU_COMMON) rtl/cpu/kianv_angstrom_cpu.sv rtl/cpu/control_unit.sv rtl/cpu/fetch_unit.sv \
       rtl/cpu/cpu_datapath.sv rtl/cpu/execution_unit.sv rtl/cpu/branch_condition.sv rtl/cpu/iterative_shifter.sv \
       rtl/cpu/load_alignment.sv rtl/cpu/store_alignment.sv rtl/cpu/load_store_unit.sv rtl/cpu/machine_mode_mmio.sv
SOC := $(CPU) \
       rtl/peripherals/console_uart.sv rtl/peripherals/machine_timer.sv \
       rtl/memory/memory_if.sv rtl/memory/unified_cache.sv rtl/memory/qspi_memory_controller.sv \
       rtl/soc/soc_address_map.sv rtl/soc/kianv_angstrom_soc.sv
QSPI_CLOCK := boards/common/qspi_clock.sv
QSPI_PADS := $(QSPI_CLOCK) boards/common/qspi_pads.sv
UART_LEDS := boards/common/uart_activity_leds.sv

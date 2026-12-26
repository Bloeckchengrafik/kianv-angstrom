# KianV Angstroem
# Copyright (c) 2026 Hirosh Dabui
# SPDX-License-Identifier: Apache-2.0

BOARD_OUT := build/icesugar-nano
BOARD_TOP := icesugar_nano_top
BOARD_RTL := $(SOC) $(QSPI_PADS) $(BOARD_DIR)/icesugar_nano_top.sv
BOARD_BITSTREAM := $(BOARD_OUT)/soc.bin
BOARD_BRIDGE := $(BOARD_OUT)/pmod-programmer.bin
BOARD_DTB := $(BOARD_OUT)/nano.dtb
BOARD_PCF := $(BOARD_DIR)/soc.pcf
BOARD_PNR := --lp1k --package cm36 --placer sa
BOARD_MIN_CE := 3
BOARD_ABC_GATES := cmos
BOARD_FLASH := python3 programmer/icesugar_nano.py --bridge $(BOARD_BRIDGE)
PNR_SEED ?= 9

$(BOARD_BRIDGE): programmer/programmer.sv $(BOARD_DIR)/pmod_programmer.sv $(BOARD_PCF)
	mkdir -p $(@D)
	yosys -q -l $(@:.bin=.synth.log) -p 'read_verilog -sv $(filter %.sv,$^); synth_ice40 -top icesugar_nano_programmer -json $(@:.bin=.json)'
	sed '/config_\|halted_o/d' $(BOARD_PCF) > $(@:.bin=.pcf)
	nextpnr-ice40 --lp1k --package cm36 --freq $(BOARD_FREQ_MHZ) --pcf $(@:.bin=.pcf) \
	    --json $(@:.bin=.json) --asc $(@:.bin=.asc) -l $(@:.bin=.pnr.log)
	icepack $(@:.bin=.asc) $@

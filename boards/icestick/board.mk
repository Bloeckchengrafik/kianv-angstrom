# KianV Angstroem
# Copyright (c) 2026 Hirosh Dabui
# SPDX-License-Identifier: Apache-2.0

BOARD_OUT := build
BOARD_TOP := icestick_top
BOARD_RTL := $(SOC) $(QSPI_PADS) $(UART_LEDS) $(BOARD_DIR)/icestick_top.sv
BOARD_BITSTREAM := $(BOARD_OUT)/icestick.bin
BOARD_BRIDGE := $(BOARD_OUT)/programmer/bridge.bin
BOARD_DTB := $(BOARD_OUT)/hx1k.dtb
BOARD_PCF := $(BOARD_OUT)/pins.pcf
BOARD_PNR := --hx1k --package tq144
BOARD_MIN_CE := 4
BOARD_ABC_GATES := simple
BOARD_FLASH := python3 programmer/host.py
PNR_SEED ?= 4967

$(BOARD_PCF): $(BOARD_DIR)/tt.pcf $(BOARD_DIR)/config-nor.pcf $(BOARD_DIR)/uart-leds.pcf
	mkdir -p $(@D)
	cat $^ > $@

$(BOARD_BRIDGE): programmer/programmer.sv $(BOARD_DIR)/tt.pcf
	mkdir -p $(@D)
	yosys -q -l $(@D)/synth.log -p 'read_verilog -sv $<; chparam -set CHIP 2 programmer; synth_ice40 -top programmer -abc2 -json $(@:.bin=.json)'
	nextpnr-ice40 --hx1k --package tq144 --freq 48 --seed 1 --pcf $(BOARD_DIR)/tt.pcf \
	    --json $(@:.bin=.json) --asc $(@:.bin=.asc) -l $(@D)/pnr.log
	icepack $(@:.bin=.asc) $@

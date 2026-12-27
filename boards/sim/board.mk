# KianV Angstroem
# Copyright (c) 2026 Hirosh Dabui
# SPDX-License-Identifier: Apache-2.0

BOARD_OUT := build
BOARD_TOP := sim_top
BOARD_RTL := $(SOC) $(BOARD_DIR)/sim_mem.sv $(BOARD_DIR)/sim_top.sv
BOARD_DTB := $(BOARD_OUT)/hx1k.dtb

SIM_EXE := $(BOARD_OUT)/obj_dir/V$(BOARD_TOP)
SIM_CPP := $(BOARD_DIR)/main.cpp

$(SIM_EXE): $(BOARD_RTL) $(SIM_CPP) \
            $(BOARD_OUT)/board_profile.svh
	mkdir -p $(@D)
	verilator --cc --exe --build -j $(JOBS) \
	    --top-module $(BOARD_TOP) \
	    --Mdir $(abspath $(@D)) \
	    -I$(BOARD_OUT) \
	    $(BOARD_RTL) $(abspath $(SIM_CPP))

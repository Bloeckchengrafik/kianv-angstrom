# KianV Angstroem
# Copyright (c) 2026 Hirosh Dabui
# SPDX-License-Identifier: Apache-2.0

.DEFAULT_GOAL := all
.DELETE_ON_ERROR:

CROSS ?= riscv64-unknown-elf-
JOBS ?= $(shell getconf _NPROCESSORS_ONLN)
TCC ?= 0
MICROPYTHON ?= 0
VERIFY ?= 0

BOARD ?= icestick
ifeq ($(filter $(BOARD),icestick icesugar-nano sim),)
$(error Unsupported BOARD '$(BOARD)'. Use icestick or icesugar-nano)
endif
BOARD_DIR := boards/$(BOARD)
BOARD_PROFILE := $(BOARD_DIR)/profile.h
BOARD_CLK_HZ := $(shell awk '$$2 == "KIANV_BOARD_CLK_HZ" { print $$3 }' $(BOARD_PROFILE))
BOARD_FREQ_MHZ := $(shell awk 'BEGIN { print $(BOARD_CLK_HZ) / 1000000 }')
BAUD ?= $(shell awk '$$2 == "KIANV_BOARD_UART_BAUD" { print $$3 }' $(BOARD_PROFILE))
BOARD_CPP := $(CROSS)gcc -E -P -x assembler-with-cpp -I$(BOARD_DIR)
NOR_BASE := $(shell awk '$$2 == "KIANV_BOARD_NOR_BASE" { print $$3 }' $(BOARD_PROFILE))

include boards/common/rtl.mk
include $(BOARD_DIR)/board.mk

BUILDROOT := buildroot-2025.02.12
LINUX := linux-7.4
DOWNLOADS := build/downloads
ROOTFS := $(abspath build/rootfs)
ROOTFS_OVERLAY := linux/rootfs/overlay
ROOTFS_FILES := $(addprefix $(ROOTFS_OVERLAY)/,init etc/motd etc/profile.d/kianv-motd.sh)
KERNEL_FILES := $(addprefix linux/kernel/,kernel.config build-kernel.sh \
                hvc-poll.patch hz30.patch kianv-config-nor.c)
BUILDROOT_ENV = $(if $(KIANV_BUILDROOT_HOST_LIBS),env LD_LIBRARY_PATH="$(KIANV_BUILDROOT_HOST_LIBS)")
RVFLAGS := -I$(BOARD_DIR) -mabi=ilp32 -nostdlib -static -ffreestanding -mno-relax
MACHINE_FLAGS := -fomit-frame-pointer $(addprefix -fcall-used-s,1 2 3 4 5 6 7 8 9 10 11)
SYNTH := synth_ice40 -top $(BOARD_TOP) -noabc9 -nocarry
SYNTH_SOC = $(SYNTH) -dffe_min_ce_use $(BOARD_MIN_CE) -run :map_luts; \
            opt -full; simplemap; abc -g $(BOARD_ABC_GATES); ice40_opt; $(SYNTH) -abc2 -run map_luts:
UART_OPTION = $(if $(UART),--uart "$(UART)")
TCC_REV := de6f179e17d804541d6984bb9f3237c7ec9a6b78
TCC_SRC := $(DOWNLOADS)/tcc-riscv32-$(TCC_REV).tar.gz
MICROPYTHON_SRC := $(DOWNLOADS)/micropython-1.28.0.tar.gz
MICROPYTHON_DIR := linux/rootfs/micropython
IMAGE_DIR := $(if $(filter 1,$(TCC)),build/tcc,build)
ifeq ($(MICROPYTHON),1)
ifeq ($(TCC),1)
$(error Select either the MicroPython fast-boot image or the TCC image)
endif
IMAGE_DIR := build/micropython
endif
PMOD_IMAGE := $(BOARD_OUT)/$(patsubst build/%,%,$(if $(filter build,$(IMAGE_DIR)),build/pmod-nor.bin,$(IMAGE_DIR)/pmod-nor.bin))
KERNEL_IMAGE := $(if $(filter 1,$(TCC)),build/tcc/Image,build/Image)

.PHONY: all icestick sim icesugar-nano flash console clean legal-info
all: $(BOARD_BITSTREAM) $(BOARD_BRIDGE) $(PMOD_IMAGE)

icestick icesugar-nano:
	mkdir -p build
	flock build/.board-build.lock $(MAKE) BOARD=$@ all

sim:
	mkdir -p build
	flock build/.board-build.lock $(MAKE) BOARD=$@ simulate

flash: all
	$(BOARD_FLASH) $(UART_OPTION) $(if $(filter 1,$(VERIFY)),--verify) $(BOARD_BITSTREAM) $(PMOD_IMAGE)

console:
	@device=$$($(BOARD_FLASH) $(UART_OPTION) --detect-uart) && \
	    tio -b "$(BAUD)" -m INLCRNL -o 30 "$$device"

clean:
	rm -rf build

$(BOARD_OUT)/board_profile.svh: $(BOARD_PROFILE) Makefile
	mkdir -p $(@D)
	sed -n -e "/^#define KIANV_BOARD_/ { s/^#/\`/; s/0x/32'h/; p; }" $< > $@

$(BOARD_BITSTREAM:.bin=.json): $(BOARD_RTL) $(BOARD_OUT)/board_profile.svh Makefile boards/common/rtl.mk $(BOARD_DIR)/board.mk
	mkdir -p $(@D)
	yosys -q -l $(@D)/synth.log -p 'read_verilog -sv -I$(BOARD_OUT) -DICE40_SCLK_IO $(BOARD_RTL); $(SYNTH_SOC) -json $@'

$(BOARD_BITSTREAM): $(BOARD_BITSTREAM:.bin=.json) $(BOARD_PCF)
	nextpnr-ice40 $(BOARD_PNR) --freq $(BOARD_FREQ_MHZ) --seed $(PNR_SEED) --json $< \
	    --pcf $(BOARD_PCF) --asc $(@:.bin=.asc) --report $(@D)/pnr.json -l $(@D)/pnr.log
	icepack $(@:.bin=.asc) $@

$(BOARD_OUT)/%.ld: firmware/%.ld $(BOARD_PROFILE) Makefile
	mkdir -p $(@D)
	$(BOARD_CPP) $< -o $@

$(BOARD_OUT)/boot.elf: firmware/kianv_angstrom_flash_boot.S $(BOARD_OUT)/kianv_angstrom_flash_boot.ld $(BOARD_PROFILE) firmware/kianv_angstrom_abi.h firmware/kianv_angstrom_riscv.h firmware/kianv_angstrom_sv32.h Makefile
	mkdir -p $(@D)
	$(CROSS)gcc $(RVFLAGS) -march=rv32i_zicsr_zifencei -T$(BOARD_OUT)/kianv_angstrom_flash_boot.ld -Wl,--build-id=none $< -o $@

$(BOARD_OUT)/kianv_angstrom_bios.elf: firmware/kianv_angstrom_bios_entry.S firmware/kianv_angstrom_trap.c firmware/kianv_angstrom_sv32.c \
                   firmware/kianv_angstrom_sbi.c firmware/kianv_angstrom_trap_fast.S \
                   firmware/kianv_angstrom_rv32m_trap.S firmware/kianv_angstrom_config_nor.c $(wildcard firmware/*.h) $(BOARD_OUT)/kianv_angstrom_bios.ld $(BOARD_PROFILE) Makefile
	mkdir -p $(@D)
	$(CROSS)gcc $(RVFLAGS) $(MACHINE_FLAGS) -fno-pic -fno-pie -march=rv32i_zicsr -Os -Wall -Wextra -Werror \
	    -msmall-data-limit=0 -T$(BOARD_OUT)/kianv_angstrom_bios.ld \
	    $(filter-out firmware/kianv_angstrom_trap_fast.S firmware/kianv_angstrom_rv32m_trap.S,$(filter %.c %.S,$^)) -o $@

$(BOARD_OUT)/boot.bin: $(BOARD_OUT)/boot.elf
	$(CROSS)objcopy -O binary -j .text $< $@

$(BOARD_OUT)/kianv_angstrom_bios.bin: $(BOARD_OUT)/kianv_angstrom_bios.elf
	$(CROSS)objcopy -O binary $< $@

$(BOARD_DTB): $(BOARD_DIR)/$(BOARD).dts $(BOARD_PROFILE) Makefile
	mkdir -p $(@D)
	$(BOARD_CPP) -DKIANV_ROMFS_UNIT_ADDR=$$(printf '%x' $$(( $(NOR_BASE) + 0x00400000 ))) $< | \
	    sed 's/@0x/@/g' > $@.dts
	dtc -I dts -O dtb -o $@ $@.dts

$(DOWNLOADS)/$(BUILDROOT).tar.xz:
	mkdir -p $(@D)
	curl -fL --retry 3 https://buildroot.org/downloads/$(BUILDROOT).tar.xz -o $@.tmp
	sha256sum -c --strict linux/rootfs/buildroot.sha256
	mv $@.tmp $@

$(DOWNLOADS)/$(LINUX).tar.xz:
	mkdir -p $(@D)
	curl -fL --retry 3 https://cdn.kernel.org/pub/linux/kernel/v7.x/$(LINUX).tar.xz -o $@.tmp
	sha256sum -c --strict linux/kernel/linux.sha256
	mv $@.tmp $@

$(TCC_SRC): linux/tcc/tcc.sha256
	mkdir -p $(@D)
	curl -fL --retry 3 https://codeload.github.com/sellicott/tcc-riscv32/tar.gz/$(TCC_REV) -o $@.tmp
	sha256sum -c --strict $<
	mv $@.tmp $@

$(MICROPYTHON_SRC): $(MICROPYTHON_DIR)/micropython.sha256
	mkdir -p $(@D)
	curl -fL --retry 3 https://codeload.github.com/micropython/micropython/tar.gz/refs/tags/v1.28.0 -o $@.tmp
	sha256sum -c --strict $<
	mv $@.tmp $@

build/$(BUILDROOT)/Makefile: $(DOWNLOADS)/$(BUILDROOT).tar.xz
	tar -xf $< -C build
	touch $@

build/rootfs/.config: build/$(BUILDROOT)/Makefile linux/rootfs/buildroot_defconfig
	mkdir -p $(@D)
	$(BUILDROOT_ENV) $(MAKE) -C build/$(BUILDROOT) O="$(ROOTFS)" BR2_DL_DIR="$(abspath $(DOWNLOADS))" \
	    BR2_DEFCONFIG="$(abspath linux/rootfs/buildroot_defconfig)" defconfig

build/rootfs/.built: build/rootfs/.config linux/rootfs/busybox.config
	$(BUILDROOT_ENV) $(MAKE) -C build/rootfs BR2_JLEVEL="$(JOBS)"
	touch $@

build/rootfs.romfs: build/rootfs/.built $(ROOTFS_FILES) Makefile
	cp -a $(ROOTFS_OVERLAY)/. build/rootfs/target/
	mkdir -p build/rootfs/target/data
	genromfs -d build/rootfs/target -x THIS_IS_NOT_YOUR_ROOT_FILESYSTEM -V KianV -f $@

build/tcc/rootfs.romfs: $(TCC_SRC) build/rootfs/.built linux/tcc/build-tcc.sh \
                       linux/tcc/tcc-rv32.patch linux/tcc/tcc-buildroot.patch linux/tcc/tcc-wrapper \
                       $(ROOTFS_FILES) Makefile
	mkdir -p $(@D)
	$(BUILDROOT_ENV) bash linux/tcc/build-tcc.sh "$<" "$(ROOTFS)" "$@" "$(JOBS)"

build/micropython/rootfs.romfs: $(MICROPYTHON_SRC) build/rootfs/.built $(MICROPYTHON_DIR)/build.sh \
                               $(MICROPYTHON_DIR)/stdout-interrupt.patch $(ROOTFS_FILES) Makefile
	mkdir -p $(@D)
	$(BUILDROOT_ENV) bash $(MICROPYTHON_DIR)/build.sh "$<" "$(ROOTFS)" "$@" "$(JOBS)"

build/Image: $(DOWNLOADS)/$(LINUX).tar.xz $(KERNEL_FILES)
	bash linux/kernel/build-kernel.sh "$<" "$(CROSS)" "$(JOBS)" "$@"

build/tcc/Image: $(DOWNLOADS)/$(LINUX).tar.xz $(KERNEL_FILES) linux/tcc/tcc-kernel.config
	bash linux/kernel/build-kernel.sh "$<" "$(CROSS)" "$(JOBS)" "$@" linux/tcc/tcc-kernel.config

$(PMOD_IMAGE): $(BOARD_OUT)/kianv_angstrom_bios.bin $(BOARD_DTB) $(KERNEL_IMAGE) \
               $(IMAGE_DIR)/rootfs.romfs $(BOARD_OUT)/boot.bin scripts/pack_flash.py
	mkdir -p $(@D)
	python3 scripts/pack_flash.py $@ $(filter %.bin %.dtb %/Image %.romfs,$^)

ifneq ($(filter $(BOARD),sim),)
simulate: $(SIM_EXE) $(PMOD_IMAGE)
	$(SIM_EXE) +nor_mem=$(shell pwd)/$(PMOD_IMAGE)
endif

ifeq ($(TCC),1)
legal-info: $(TCC_SRC)
endif
ifeq ($(MICROPYTHON),1)
legal-info: $(MICROPYTHON_SRC)
endif
legal-info: build/rootfs/.built $(DOWNLOADS)/$(LINUX).tar.xz
	$(BUILDROOT_ENV) $(MAKE) -C build/rootfs legal-info
ifeq ($(TCC),1)
	mkdir -p build/rootfs/legal-info/tcc
	cp $(TCC_SRC) $(addprefix linux/tcc/,tcc-rv32.patch tcc-buildroot.patch build-tcc.sh) build/rootfs/legal-info/tcc/
endif
ifeq ($(MICROPYTHON),1)
	mkdir -p build/rootfs/legal-info/micropython
	cp $(MICROPYTHON_SRC) $(addprefix $(MICROPYTHON_DIR)/,stdout-interrupt.patch build.sh) build/rootfs/legal-info/micropython/
endif

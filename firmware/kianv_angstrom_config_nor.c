// KianV Angstroem
// Copyright (c) 2026 Hirosh Dabui
// SPDX-License-Identifier: Apache-2.0

#include "kianv_angstrom_abi.h"
#include "kianv_angstrom_config_nor.h"
#include "kianv_angstrom_sv32.h"

#define SPI_PINS (*(volatile unsigned char *)(UART_BASE + CONFIG_SPI_OFFSET))
#define UART_LSR (*(volatile unsigned char *)(UART_BASE + UART_LSR_OFFSET))

enum {
    DATA_OFFSET = 0x100000, NOR_PAGE_SIZE = 256, NOR_SECTOR_SIZE = 4096,
    MICRON_N25Q032 = 0x20ba16, WINBOND_W25Q16 = 0xef4015,
    MICRON_DATA_SIZE = 0x300000, WINBOND_DATA_SIZE = 0x100000,
    SPI_CS_HIGH = 1u << 2, SPI_CLOCK_HIGH = 1u << 1,
    SPI_FIRST_BIT = 1u << 7, SPI_SELECT = 0,
    BYTE_BITS = 8, ADDRESS_HIGH_SHIFT = 2 * BYTE_BITS,
    NOR_FID_PROBE = 0, NOR_FID_READ = 1, NOR_FID_PROGRAM = 2, NOR_FID_ERASE = 3, NOR_FID_STATUS = 4,
    ERR_IO = -13, ERR_UNSUPPORTED = -2, ERR_PARAM = -3, ERR_ADDRESS = -5
};

enum {
    NOR_RELEASE_POWER_DOWN = 0xab,
    NOR_READ_JEDEC_ID = 0x9f,
    NOR_READ_STATUS = 0x05,
    NOR_READ_DATA = 0x03,
    NOR_WRITE_ENABLE = 0x06,
    NOR_PAGE_PROGRAM = 0x02,
    NOR_SECTOR_ERASE = 0x20,
    MICRON_READ_FLAG_STATUS = 0x70,
    MICRON_CLEAR_FLAG_STATUS = 0x50
};

enum {
    NOR_STATUS_BUSY = 1, NOR_STATUS_WRITE_ENABLED = 2,
    MICRON_FLAG_ERRORS = 0x3a, NOR_WAKE_TICKS = 40
};

static unsigned data_size;
static unsigned micron_flags;

static unsigned transfer(unsigned byte)
{
    unsigned reply = 0;
    for (unsigned bit = SPI_FIRST_BIT; bit; bit >>= 1) {
        unsigned data = !!(byte & bit);
        SPI_PINS = data;
        SPI_PINS = data | SPI_CLOCK_HIGH;
        reply = (reply << 1) | (UART_LSR >> UART_LSR_SPI_MISO_BIT);
        SPI_PINS = data;
    }
    return reply;
}

static void command(unsigned opcode)
{
    SPI_PINS = SPI_SELECT;
    transfer(opcode);
    SPI_PINS = SPI_CS_HIGH;
}

static unsigned read_status(unsigned opcode)
{
    SPI_PINS = SPI_SELECT;
    transfer(opcode);
    unsigned result = transfer(0);
    SPI_PINS = SPI_CS_HIGH;
    return result;
}

static void addressed(unsigned opcode, unsigned offset)
{
    unsigned address = DATA_OFFSET + offset;
    SPI_PINS = SPI_SELECT;
    transfer(opcode);
    transfer(address >> ADDRESS_HIGH_SHIFT);
    transfer(address >> BYTE_BITS);
    transfer(address);
}

int config_nor(unsigned fid, unsigned offset, unsigned pa, unsigned length,
               unsigned *value)
{
    if (fid == NOR_FID_PROBE) {
        command(NOR_RELEASE_POWER_DOWN);
        unsigned start = MACHINE_MTIME[TIMER_LOW_WORD];
        while (MACHINE_MTIME[TIMER_LOW_WORD] - start < NOR_WAKE_TICKS) {}
        SPI_PINS = SPI_SELECT;
        transfer(NOR_READ_JEDEC_ID);
        unsigned vendor = transfer(0);
        unsigned type = transfer(0);
        unsigned capacity = transfer(0);
        SPI_PINS = SPI_CS_HIGH;
        unsigned id = (vendor << ADDRESS_HIGH_SHIFT) | (type << BYTE_BITS) | capacity;
        micron_flags = id == MICRON_N25Q032;
        data_size = micron_flags ? MICRON_DATA_SIZE :
                    id == WINBOND_W25Q16 ? WINBOND_DATA_SIZE : 0;
        *value = data_size;
        return data_size ? 0 : ERR_UNSUPPORTED;
    }

    if (!data_size)
        return ERR_UNSUPPORTED;
    if (fid == NOR_FID_STATUS) {
        unsigned status = read_status(NOR_READ_STATUS);
        *value = status & NOR_STATUS_BUSY;
        if (*value)
            return 0;
        if (!micron_flags)
            return (status & NOR_STATUS_WRITE_ENABLED) ? ERR_IO : 0;

        return (read_status(MICRON_READ_FLAG_STATUS) & MICRON_FLAG_ERRORS) ? ERR_IO : 0;
    }
    if (fid != NOR_FID_READ && fid != NOR_FID_PROGRAM && fid != NOR_FID_ERASE)
        return ERR_UNSUPPORTED;

    unsigned count = fid == NOR_FID_ERASE ? NOR_SECTOR_SIZE : length;
    if (!count || offset >= data_size || count > data_size - offset)
        return ERR_PARAM;
    if (fid == NOR_FID_ERASE) {
        if (offset & (NOR_SECTOR_SIZE - 1))
            return ERR_PARAM;
    } else {
        if (length > NOR_PAGE_SIZE ||
            (fid == NOR_FID_PROGRAM && length > NOR_PAGE_SIZE - (offset & (NOR_PAGE_SIZE - 1))))
            return ERR_PARAM;
        if (pa < SV32_RAM_BASE || pa >= SV32_RAM_END || length > SV32_RAM_END - pa)
            return ERR_ADDRESS;
    }

    if (read_status(NOR_READ_STATUS) & NOR_STATUS_BUSY)
        return ERR_IO;
    unsigned char *buffer = (unsigned char *)pa;
    if (fid == NOR_FID_READ) {
        addressed(NOR_READ_DATA, offset);
        for (unsigned i = 0; i < length; ++i)
            buffer[i] = transfer(0);
    } else {
        if (micron_flags)
            command(MICRON_CLEAR_FLAG_STATUS);
        command(NOR_WRITE_ENABLE);
        if (!(read_status(NOR_READ_STATUS) & NOR_STATUS_WRITE_ENABLED))
            return ERR_IO;
        addressed(fid == NOR_FID_ERASE ? NOR_SECTOR_ERASE : NOR_PAGE_PROGRAM, offset);
        if (fid == NOR_FID_PROGRAM)
            for (unsigned i = 0; i < length; ++i)
                transfer(buffer[i]);
    }
    SPI_PINS = SPI_CS_HIGH;
    return 0;
}

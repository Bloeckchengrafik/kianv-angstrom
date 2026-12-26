// KianV Angstroem
// Copyright (c) 2026 Hirosh Dabui
// SPDX-License-Identifier: Apache-2.0

#pragma once

#define INSN_BYTES          4
#define WORD_ALIGNMENT_MASK (INSN_BYTES - 1)
#define OPCODE_MASK         0x7f
#define GPR_MASK            0x1f
#define RD_SHIFT            7
#define FUNCT3_SHIFT        12
#define RS1_SHIFT           15
#define RS2_SHIFT           20
#define FUNCT7_SHIFT        25
#define AMO_FUNCT5_SHIFT    27
#define RD_FIELD_MASK       (GPR_MASK << RD_SHIFT)
#define FUNCT3_FIELD_MASK   (7 << FUNCT3_SHIFT)
#define FUNCT7_FIELD_MASK   0xfe000000

#define OPCODE_AMO          0x2f
#define OPCODE_OP           0x33
#define OPCODE_SYSTEM       0x73
#define ECALL               0x00000073
#define EBREAK              0x00100073
#define SRET                0x10200073
#define WFI                 0x10500073
#define SFENCE_VMA          0x12000073
#define SFENCE_VMA_MASK     (FUNCT7_FIELD_MASK | FUNCT3_FIELD_MASK | RD_FIELD_MASK | OPCODE_MASK)

#define CSR_NUMBER_SHIFT    20
#define CSR_FIELD_MASK      0xfff00000
#define CSR_OP_MASK         3
#define CSR_RW              1
#define CSR_RS              2
#define CSR_IMMEDIATE       4
#define CSRRSI              6
#define CSRRCI              7
#define CSR_ENCODING(csr, funct3, rs1) \
    (((csr) << CSR_NUMBER_SHIFT) | ((funct3) << FUNCT3_SHIFT) | ((rs1) << RS1_SHIFT) | OPCODE_SYSTEM)

#define CSR_SSTATUS         0x100
#define CSR_SIE             0x104
#define CSR_STVEC           0x105
#define CSR_SCOUNTEREN      0x106
#define CSR_SENVCFG         0x10a
#define CSR_SSCRATCH        0x140
#define CSR_SEPC            0x141
#define CSR_SCAUSE          0x142
#define CSR_STVAL           0x143
#define CSR_SIP             0x144
#define CSR_SATP            0x180
#define CSR_USER_COUNTER_BASE 0xc00
#define CSR_TIME            0xc01
#define CSR_TIMEH           0xc81

#define SSTATUS_SIE         (1 << 1)
#define SSTATUS_SPIE        (1 << 5)
#define SSTATUS_SPP         (1 << 8)
#define SSTATUS_SUM         (1 << 18)
#define SSTATUS_MXR         (1 << 19)
#define SIE_STIE            (1 << 5)
#define SIP_STIP            (1 << 5)
#define SCOUNTEREN_TM       (1 << 1)
#define STVEC_MODE_MASK     3
#define STVEC_VECTORED      1
#define SATP_BARE           0
#define SATP_MODE_SHIFT     31
#define SATP_MODE_SV32      0x80000000
#define SATP_PPN_MASK       0x003fffff

#define TRAP_FETCH_ACCESS_FAULT     1
#define TRAP_ILLEGAL_INSN           2
#define TRAP_BREAKPOINT             3
#define TRAP_LOAD_MISALIGNED        4
#define TRAP_LOAD_ACCESS_FAULT      5
#define TRAP_STORE_AMO_MISALIGNED   6
#define TRAP_STORE_AMO_ACCESS_FAULT 7
#define TRAP_ECALL_FROM_U_MODE      8
#define TRAP_FETCH_PAGE_FAULT       12
#define TRAP_LOAD_PAGE_FAULT        13
#define TRAP_STORE_AMO_PAGE_FAULT   15
#define SUPERVISOR_TIMER_IRQ        5
#define SCAUSE_INTERRUPT_SHIFT      31

#define PTE_V              (1 << 0)
#define PTE_R              (1 << 1)
#define PTE_W              (1 << 2)
#define PTE_X              (1 << 3)
#define PTE_U              (1 << 4)
#define PTE_A              (1 << 6)
#define PTE_D              (1 << 7)
#define PTE_PPN_SHIFT      10
#define PTE_BYTES_SHIFT    2
#define PAGE_SHIFT         12
#define PAGE_SIZE          (1 << PAGE_SHIFT)
#define VPN_BITS           10
#define VPN_MASK           ((1 << VPN_BITS) - 1)
#define MEGAPAGE_SHIFT     (PAGE_SHIFT + VPN_BITS)

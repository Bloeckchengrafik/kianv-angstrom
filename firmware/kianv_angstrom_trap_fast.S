// KianV Angstroem
// Copyright (c) 2026 Hirosh Dabui
// SPDX-License-Identifier: Apache-2.0

#include "kianv_angstrom_abi.h"
#include "kianv_angstrom_sbi.h"
#include "kianv_angstrom_sv32.h"

    lw t0, MACHINE_TRAP_CAUSE_OFFSET(tp)
    addi a4, t0, -MACHINE_TLB_FETCH_MISS
    sltiu t1, a4, MACHINE_TLB_STORE_MISS - MACHINE_TLB_FETCH_MISS + 1
    bnez t1, .Ltlb_miss
    addi t0, t0, -TRAP_ILLEGAL_INSN
    bnez t0, .Ltrap_slow
    andi t0, x31, OPCODE_MASK
    li t1, OPCODE_SYSTEM
    bne t0, t1, .Lnon_system
    lw t0, SUPERVISOR_USER_OFFSET(gp)
    bnez t0, .Ltrap_slow
    beq x31, t1, .Lsbi_console  // ECALL is exactly OPCODE_SYSTEM.

    li t0, SFENCE_VMA_MASK
    and t0, x31, t0
    li t1, SFENCE_VMA
    bne t0, t1, .Ldecode_system
    li a4, MACHINE_TLB_FLUSH
    lw a2, SUPERVISOR_STATUS_OFFSET(gp)
.Lupdate_machine_flags:

    lw t0, SUPERVISOR_SATP_OFFSET(gp)
    slt t0, t0, zero
    or a4, a4, t0
    lw t0, SUPERVISOR_IE_OFFSET(gp)
    beqz t0, .Lcommit_machine_flags
    andi t0, a2, SSTATUS_SIE
    or a4, a4, t0
.Lcommit_machine_flags:
    sw a4, MACHINE_FLAGS_OFFSET(tp)
    andi t0, a4, MACHINE_TLB_FLUSH
    beqz t0, .Lwrite_rd
.Lresume_next:
    addi x30, x30, INSN_BYTES
    mret

.Ldecode_system:
    // The SYSTEM opcode is known. Discard it and rd in one shift.
    srli t0, x31, FUNCT3_SHIFT
    li t1, CSR_ENCODING(CSR_SSTATUS, CSRRCI, SSTATUS_SIE) >> FUNCT3_SHIFT
    beq t0, t1, .Ldisable_supervisor_irqs
    li t1, CSR_ENCODING(CSR_SSTATUS, CSRRSI, SSTATUS_SIE) >> FUNCT3_SHIFT
    beq t0, t1, .Lenable_supervisor_irqs
    li t1, CSR_ENCODING(CSR_TIME, CSR_RS, GPR_X0) >> FUNCT3_SHIFT
    beq t0, t1, .Lread_time_low
    li t1, CSR_ENCODING(CSR_TIMEH, CSR_RS, GPR_X0) >> FUNCT3_SHIFT
    beq t0, t1, .Lread_time_high
    andi t0, t0, ~(GPR_MASK << (RS1_SHIFT - FUNCT3_SHIFT))
    li t1, CSR_ENCODING(CSR_SSTATUS, CSR_RS, GPR_X0) >> FUNCT3_SHIFT
    bne t0, t1, .Laccess_trap_csr
    srli a0, x31, RS1_SHIFT
    andi a0, a0, GPR_MASK
    jal read_su_gpr
    lw a1, SUPERVISOR_STATUS_OFFSET(gp)
    beqz a0, .Lwrite_rd
    li t0, SSTATUS_SIE
    bne a0, t0, .Ltrap_slow
.Lenable_supervisor_irqs:
    lw a1, SUPERVISOR_STATUS_OFFSET(gp)
    ori a2, a1, SSTATUS_SIE
    j .Lupdate_supervisor_status
.Ldisable_supervisor_irqs:
    lw a1, SUPERVISOR_STATUS_OFFSET(gp)
    andi a2, a1, ~SSTATUS_SIE
.Lupdate_supervisor_status:
    beq a1, a2, .Lwrite_rd
    sw a2, SUPERVISOR_STATUS_OFFSET(gp)
    li a4, 0
    j .Lupdate_machine_flags

.Laccess_trap_csr:

    li t0, CSR_SSCRATCH << CSR_NUMBER_SHIFT
    sub t0, x31, t0
    srli t1, t0, 22
    bnez t1, .Ltrap_slow
    srli t1, t0, 18
    andi t1, t1, 12
    add t2, gp, t1
    lw a1, SUPERVISOR_SCRATCH_OFFSET(t2)
    srli a0, x31, FUNCT3_SHIFT
    andi a0, a0, 255
    li t0, CSR_RS
    beq a0, t0, .Lwrite_rd
    andi t0, a0, 7
    addi t0, t0, -1
    bnez t0, .Ltrap_slow
    srli a0, a0, 3
    jal read_su_gpr
    li t0, SUPERVISOR_EPC_OFFSET - SUPERVISOR_SCRATCH_OFFSET
    bne t1, t0, .Lstore_trap_csr
    andi a0, a0, ~WORD_ALIGNMENT_MASK
.Lstore_trap_csr:
    sw a0, SUPERVISOR_SCRATCH_OFFSET(t2)
    j .Lwrite_rd

.Lsbi_console:
    csrr t0, SU_GPR_CSR_BASE + GPR_A7
    addi t0, t0, -SBI_EXT_LEGACY_CONSOLE_PUTCHAR
    li t1, UART_BASE
    bnez t0, .Lsbi_getchar
.Lwait_for_uart_tx:
    lw t0, UART_LSR_OFFSET(t1)
    andi t0, t0, UART_LSR_THRE
    beqz t0, .Lwait_for_uart_tx
    csrr t0, SU_GPR_CSR_BASE + GPR_A0
    andi t0, t0, 255
    sw t0, UART_DATA_OFFSET(t1)
    csrw SU_GPR_CSR_BASE + GPR_A0, zero
    j .Lresume_next

.Lsbi_getchar:
    addi t0, t0, SBI_EXT_LEGACY_CONSOLE_PUTCHAR - SBI_EXT_LEGACY_CONSOLE_GETCHAR
    bnez t0, .Ltrap_slow
    lw t0, UART_LSR_OFFSET(t1)
    andi t0, t0, UART_LSR_DR
    li a0, -1
    beqz t0, .Lreturn_char
    lw a0, UART_DATA_OFFSET(t1)
.Lreturn_char:
    csrw SU_GPR_CSR_BASE + GPR_A0, a0
    j .Lresume_next

.Lread_time_low:
    li t0, MTIME_ADDRESS
    lw a1, 0(t0)
    j .Lwrite_rd
.Lread_time_high:
    li t0, MTIME_ADDRESS
    lw a1, 4(t0)
    j .Lwrite_rd

.Lnon_system:
#include "kianv_angstrom_rv32m_trap.S"
.Lwrite_rd:

    srli a0, x31, RD_SHIFT
    andi a0, a0, GPR_MASK
    beqz a0, .Lresume_next
    jal write_su_gpr
    j .Lresume_next

.Ltlb_miss:

    lw t0, SUPERVISOR_USER_OFFSET(gp)
    bnez t0, .Ltrap_slow
    lw t0, SUPERVISOR_SATP_OFFSET(gp)
    li t1, SATP_MODE_SV32 | (SV32_RAM_BASE >> PAGE_SHIFT)
    bltu t0, t1, .Ltrap_slow
    li t1, SATP_MODE_SV32 | (SV32_RAM_END >> PAGE_SHIFT)
    bgeu t0, t1, .Ltrap_slow
    srli t1, x31, MEGAPAGE_SHIFT - PTE_BYTES_SHIFT
    andi t1, t1, ~WORD_ALIGNMENT_MASK
    slli t0, t0, PAGE_SHIFT
    add t0, t0, t1
    lw t0, 0(t0)
    li t1, SV32_RAM_END >> PTE_BYTES_SHIFT
    bgeu t0, t1, .Ltrap_slow
    li t4, VPN_MASK << PAGE_SHIFT
    and t4, t4, x31
    andi t2, t0, PTE_V | PTE_R | PTE_W | PTE_X | PTE_U | PTE_A | PTE_D
    addi t2, t2, -PTE_V
    bnez t2, .Lmegapage_leaf
    li t2, SV32_RAM_BASE >> PTE_BYTES_SHIFT
    bltu t0, t2, .Ltrap_slow
    slli t0, t0, PTE_BYTES_SHIFT
    li t2, -PAGE_SIZE
    and t0, t0, t2
    srli t4, t4, PAGE_SHIFT - PTE_BYTES_SHIFT
    add t0, t0, t4
    lw t0, 0(t0)
    bgeu t0, t1, .Ltrap_slow
    li t4, 0
    li a2, 0
    j .Lcheck_leaf_permissions
.Lmegapage_leaf:
    li t2, VPN_MASK << PTE_PPN_SHIFT
    and t2, t0, t2
    bnez t2, .Ltrap_slow
    li a2, TLB_MEGA
.Lcheck_leaf_permissions:
    li t1, (SV32_RAM_BASE & -(1 << MEGAPAGE_SHIFT)) >> PTE_BYTES_SHIFT
    bltu t0, t1, .Ltrap_slow
    andi t1, t0, PTE_V | PTE_R | PTE_W | PTE_U | PTE_A | PTE_D
    li t2, PTE_V | PTE_R | PTE_W | PTE_A | PTE_D
    bne t1, t2, .Ltrap_slow
    andi t1, t0, PTE_X
    bnez t1, .Lexecutable_leaf
    beqz a4, .Ltrap_slow
    ori a2, a2, TLB_R | TLB_W
    j .Lpack_tlb_entry
.Lexecutable_leaf:
    ori a2, a2, TLB_X | TLB_R | TLB_W
.Lpack_tlb_entry:

    slli t0, t0, PTE_BYTES_SHIFT
    li t2, -PAGE_SIZE
    and t0, t0, t2
    or t0, t0, t4
    li t1, SV32_RAM_BASE
    bgeu t0, t1, .Lfill_tlb
    li t1, SV32_STORE
    beq a4, t1, .Ltrap_slow
    andi t1, a2, TLB_MEGA
    bnez t1, .Lfill_tlb
    andi a2, a2, ~TLB_W
.Lfill_tlb:
    or t0, t0, a2
    sw x31, MACHINE_TLB_VPN_OFFSET(tp)
    sw t0, MACHINE_TLB_ENTRY_OFFSET(tp)
    mret

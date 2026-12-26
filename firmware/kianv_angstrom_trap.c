// KianV Angstroem
// Copyright (c) 2026 Hirosh Dabui
// SPDX-License-Identifier: Apache-2.0

#include "kianv_angstrom_abi.h"
#include "kianv_angstrom_sbi.h"
#include "kianv_angstrom_sv32.h"

static const unsigned boot_hart_id = 0;

struct supervisor {
    unsigned user;
    unsigned sstatus, sie, scounteren, stvec;
    unsigned sscratch, sepc, scause, stval, satp;
    unsigned reserved_pa;
};
struct supervisor supervisor_state;

_Static_assert(__builtin_offsetof(struct supervisor, user) == SUPERVISOR_USER_OFFSET &&
               __builtin_offsetof(struct supervisor, sstatus) == SUPERVISOR_STATUS_OFFSET &&
               __builtin_offsetof(struct supervisor, sie) == SUPERVISOR_IE_OFFSET &&
               __builtin_offsetof(struct supervisor, stvec) == SUPERVISOR_TVEC_OFFSET &&
               __builtin_offsetof(struct supervisor, sscratch) == SUPERVISOR_SCRATCH_OFFSET &&
               __builtin_offsetof(struct supervisor, sepc) == SUPERVISOR_EPC_OFFSET &&
               __builtin_offsetof(struct supervisor, scause) == SUPERVISOR_CAUSE_OFFSET &&
               __builtin_offsetof(struct supervisor, stval) == SUPERVISOR_TVAL_OFFSET &&
               __builtin_offsetof(struct supervisor, satp) == SUPERVISOR_SATP_OFFSET,
               "kianv_angstrom_trap_fast.S state layout");

static void control(unsigned flags)
{
    const struct supervisor *state = &supervisor_state;
    if ((state->satp >> SATP_MODE_SHIFT) || state->user)
        flags |= MACHINE_TRANSLATE;
    if ((state->sie & SIE_STIE) &&
        (state->user || (state->sstatus & SSTATUS_SIE)))
        flags |= MACHINE_TIMER_IRQ_ENABLE;
    MACHINE_CONTROL(MACHINE_FLAGS_OFFSET) = flags;
}

unsigned machine_init(void)
{
    static const unsigned boot_uart_delay_ticks = (KIANV_BOARD_CLK_HZ / 64) * 3 / 2;
    static const char banner[] =
        "\r\n"
        "  _  __ _             __     __\r\n"
        " | |/ /(_) __ _ _ __  \\ \\   / /\r\n"
        " | ' / | |/ _` | '_ \\  \\ \\ / /\r\n"
        " | . \\ | | (_| | | | |  \\ V /\r\n"
        " |_|\\_\\|_|\\__,_|_| |_|   \\_/\r\n"
        "         KianV Angstroem\r\n\r\n";
    unsigned started = MACHINE_MTIME[TIMER_LOW_WORD];
    while (MACHINE_MTIME[TIMER_LOW_WORD] - started < boot_uart_delay_ticks) {}
    for (const char *p = banner; *p; ++p)
        sbi_console_putchar(*p);
    write_su_gpr(GPR_A0, boot_hart_id);
    write_su_gpr(GPR_A1, LINUX_DTB_ADDRESS);
    control(MACHINE_TLB_FLUSH | MACHINE_LR_CANCEL);
    return PSRAM_BASE;
}

static unsigned timer_pending(void)
{
    unsigned hi, lo;
    do {
        hi = MACHINE_MTIME[TIMER_HIGH_WORD];
        lo = MACHINE_MTIME[TIMER_LOW_WORD];
    } while (hi != MACHINE_MTIME[TIMER_HIGH_WORD]);
    unsigned cmp_hi = MACHINE_MTIMECMP[TIMER_HIGH_WORD];
    return hi > cmp_hi || (hi == cmp_hi && lo >= MACHINE_MTIMECMP[TIMER_LOW_WORD]) ? SIP_STIP : 0;
}

static unsigned csr(unsigned insn, unsigned *flags)
{
    enum {
        CSR_TIMEH_BIT = 1u << 7,
        STVEC_RESERVED_MODE_BIT = 1u << 1,
        SATP_WRITABLE = SATP_MODE_SV32 | SATP_PPN_MASK,
        SSTATUS_WRITABLE = SSTATUS_SIE | SSTATUS_SPIE | SSTATUS_SPP | SSTATUS_SUM | SSTATUS_MXR
    };

    struct supervisor *state = &supervisor_state;
    unsigned number = insn >> CSR_NUMBER_SHIFT;
    unsigned op = (insn >> FUNCT3_SHIFT) & CSR_OP_MASK;
    unsigned rs = (insn >> RS1_SHIFT) & GPR_MASK;
    unsigned write = op == CSR_RW || rs != GPR_X0;
    unsigned old, mask = ~0u;
    unsigned *reg = 0;

    if (!op || (state->user && number < CSR_USER_COUNTER_BASE))
        return TRAP_ILLEGAL_INSN;
    switch (number) {
    case CSR_SSTATUS: reg = &state->sstatus; mask = SSTATUS_WRITABLE; break;
    case CSR_SIE: reg = &state->sie; mask = SIE_STIE; break;
    case CSR_STVEC: reg = &state->stvec; mask = ~(unsigned)STVEC_RESERVED_MODE_BIT; break;
    case CSR_SCOUNTEREN: reg = &state->scounteren; mask = SCOUNTEREN_TM; break;
    case CSR_SENVCFG: old = 0; break;
    case CSR_SSCRATCH: reg = &state->sscratch; break;
    case CSR_SEPC: reg = &state->sepc; mask = ~(unsigned)WORD_ALIGNMENT_MASK; break;
    case CSR_SCAUSE: reg = &state->scause; break;
    case CSR_STVAL: reg = &state->stval; break;
    case CSR_SIP: old = timer_pending(); break;
    case CSR_SATP: reg = &state->satp; mask = SATP_WRITABLE; break;
    case CSR_TIME:
    case CSR_TIMEH:
        if (write || (state->user && !(state->scounteren & SCOUNTEREN_TM)))
            return TRAP_ILLEGAL_INSN;
        unsigned half = (number & CSR_TIMEH_BIT) ? TIMER_HIGH_WORD : TIMER_LOW_WORD;
        old = MACHINE_MTIME[half];
        break;
    default: return TRAP_ILLEGAL_INSN;
    }
    if (reg) {
        old = *reg;
        if (write) {
            unsigned arg = insn & (CSR_IMMEDIATE << FUNCT3_SHIFT) ? rs : read_su_gpr(rs);
            unsigned next = op == CSR_RW ? arg
                          : op == CSR_RS   ? old | arg
                                            : old & ~arg;
            if (reg == &state->satp ||
                (reg == &state->sstatus && ((old ^ next) & (SSTATUS_SUM | SSTATUS_MXR))))
                *flags |= MACHINE_TLB_FLUSH;
            if (reg == &state->satp && !(next >> SATP_MODE_SHIFT))
                next = SATP_BARE;
            *reg = next & mask;
        }
    }
    write_su_gpr((insn >> RD_SHIFT) & GPR_MASK, old);
    return 0;
}

static unsigned atomic(unsigned insn, unsigned *tval, unsigned *flags)
{
    enum {
        AMOADD_W = 0, AMOSWAP_W = 1, LR_W = 2, SC_W = 3,
        AMOXOR_W = 4, AMOOR_W = 8, AMOAND_W = 12,
        AMOMIN_W = 16, AMOMAX_W = 20, AMOMINU_W = 24, AMOMAXU_W = 28,
        AMO_LOW_BITS_MASK = 3,
        SV32_PAGE_OFFSET_MASK = PAGE_SIZE - 1
    };

    struct supervisor *state = &supervisor_state;
    unsigned op = insn >> AMO_FUNCT5_SHIFT, rs2 = (insn >> RS2_SHIFT) & GPR_MASK;
    if ((op == LR_W && rs2 != GPR_X0) || (op > SC_W && (op & AMO_LOW_BITS_MASK)))
        return TRAP_ILLEGAL_INSN;

    unsigned va = read_su_gpr((insn >> RS1_SHIFT) & GPR_MASK);
    *tval = va;
    if (va & WORD_ALIGNMENT_MASK)
        return op == LR_W ? TRAP_LOAD_MISALIGNED : TRAP_STORE_AMO_MISALIGNED;
    unsigned translation;
    unsigned fault = sv32_walk(state->satp, state->sstatus,
                               state->user, va,
                               op == LR_W ? SV32_LOAD : SV32_STORE, &translation);
    if (fault)
        return fault;
    unsigned pa = (translation & ~(unsigned)SV32_PAGE_OFFSET_MASK) |
                  (va & SV32_PAGE_OFFSET_MASK);

    if (pa >= SV32_RAM_END)
        return op == LR_W ? TRAP_LOAD_ACCESS_FAULT : TRAP_STORE_AMO_ACCESS_FAULT;
    if (pa < SV32_RAM_BASE)
        return op == LR_W ? TRAP_LOAD_ACCESS_FAULT : TRAP_STORE_AMO_ACCESS_FAULT;

    unsigned value = op == LR_W ? 0 : read_su_gpr(rs2), old;
    volatile unsigned *word = MMIO(pa);

    if (op == SC_W) {
        old = !(MACHINE_CONTROL(MACHINE_LR_VALID_OFFSET) & MACHINE_LR_VALID) ||
              pa != state->reserved_pa;
        if (!old) *word = value;
        *flags |= MACHINE_LR_CANCEL;
    } else {
        old = *word;
        if (op == LR_W) {
            state->reserved_pa = pa;
            *flags |= MACHINE_LR_RESERVE;
        } else {
            switch (op) {
            case AMOADD_W:  value += old; break;
            case AMOSWAP_W: break;
            case AMOXOR_W:  value ^= old; break;
            case AMOOR_W:   value |= old; break;
            case AMOAND_W:  value &= old; break;
            case AMOMIN_W:  if ((int)old < (int)value) value = old; break;
            case AMOMAX_W:  if ((int)old > (int)value) value = old; break;
            case AMOMINU_W: if (old < value) value = old; break;
            case AMOMAXU_W: if (old > value) value = old; break;
            }
            *word = value;
            *flags |= MACHINE_LR_CANCEL;
        }
    }
    write_su_gpr((insn >> RD_SHIFT) & GPR_MASK, old);
    return 0;
}

static unsigned handle_trapped_instruction(unsigned insn, unsigned *next, unsigned *tval, unsigned *flags)
{
    enum {
        AMO_WORD_FUNCT3 = 2,
        AMO_WORD_MASK = FUNCT3_FIELD_MASK | OPCODE_MASK,
        AMO_WORD_ENCODING = (AMO_WORD_FUNCT3 << FUNCT3_SHIFT) | OPCODE_AMO
    };

    struct supervisor *state = &supervisor_state;
    if ((insn & AMO_WORD_MASK) == AMO_WORD_ENCODING) {
        return atomic(insn, tval, flags);
    } else if (insn == EBREAK) {
        *tval = *next - INSN_BYTES;
        return TRAP_BREAKPOINT;
    } else if (insn == ECALL) {
        *tval = 0;
        if (state->user) return TRAP_ECALL_FROM_U_MODE;
        sbi_dispatch_ecall();
    } else if ((insn & OPCODE_MASK) == OPCODE_SYSTEM && (insn & FUNCT3_FIELD_MASK)) {
        return csr(insn, flags);
    } else if (!state->user && (insn & SFENCE_VMA_MASK) == SFENCE_VMA) {
        *flags |= MACHINE_TLB_FLUSH;
    } else if (!state->user && insn == SRET) {
        state->user = !(state->sstatus & SSTATUS_SPP);
        state->sstatus = (state->sstatus & ~(SSTATUS_SPP | SSTATUS_SIE)) |
                         ((state->sstatus & SSTATUS_SPIE) ? SSTATUS_SIE : 0) |
                         SSTATUS_SPIE;
        *next = state->sepc;
        if (state->user) *flags |= MACHINE_TLB_FLUSH;
    } else if (state->user || insn != WFI) {
        return TRAP_ILLEGAL_INSN;
    }
    return 0;
}

unsigned handle_trap(unsigned pc, unsigned tval)
{
    struct supervisor *state = &supervisor_state;
    unsigned cause = MACHINE_CONTROL(MACHINE_TRAP_CAUSE_OFFSET), next = pc, flags = 0;
    if (cause >= MACHINE_TLB_FETCH_MISS && cause <= MACHINE_TLB_STORE_MISS) {
        unsigned translation;
        cause = sv32_walk(state->satp, state->sstatus,
                          state->user, tval, cause - MACHINE_TLB_FETCH_MISS, &translation);
        if (!cause) {
            MACHINE_CONTROL(MACHINE_TLB_VPN_OFFSET) = tval;
            MACHINE_CONTROL(MACHINE_TLB_ENTRY_OFFSET) = translation;
            return pc;
        }
    } else if (cause == TRAP_ILLEGAL_INSN) {
        next += INSN_BYTES;
        cause = handle_trapped_instruction(tval, &next, &tval, &flags);
        if (!cause) {
            control(flags);
            return next;
        }
    } else if (cause == MACHINE_TIMER_TRAP) {
        cause = (1u << SCAUSE_INTERRUPT_SHIFT) | SUPERVISOR_TIMER_IRQ;
    }

    state->sepc = pc;
    state->scause = cause;
    state->stval = tval;
    state->sstatus = (state->sstatus & ~(SSTATUS_SPIE | SSTATUS_SIE | SSTATUS_SPP)) |
                     ((state->sstatus & SSTATUS_SIE) ? SSTATUS_SPIE : 0) |
                     (state->user ? 0 : SSTATUS_SPP);
    if (state->user) flags |= MACHINE_TLB_FLUSH;
    state->user = 0;
    control(flags | MACHINE_LR_CANCEL);
    next = state->stvec & ~(unsigned)STVEC_MODE_MASK;
    if ((cause >> SCAUSE_INTERRUPT_SHIFT) && (state->stvec & STVEC_VECTORED))
        next += INSN_BYTES * (cause & MACHINE_IRQ_VECTOR_MASK);
    return next;
}

// KianV Angstroem
// Copyright (c) 2026 Hirosh Dabui
// SPDX-License-Identifier: Apache-2.0

#include "kianv_angstrom_abi.h"
#include "kianv_angstrom_sv32.h"

enum { ROOT_LEVEL = 1, LAST_LEVEL = 0 };

static const unsigned romfs_base = KIANV_BOARD_NOR_BASE + 0x00400000u;
static const unsigned romfs_end = KIANV_BOARD_NOR_BASE + 0x00700000u;

static int is_context_ram(unsigned ppn)
{
    return ppn >= (SV32_RAM_BASE >> PAGE_SHIFT) && ppn < (SV32_RAM_END >> PAGE_SHIFT);
}

static int can_cache_megapage(unsigned ppn, unsigned user)
{
    if (ppn >= (PSRAM_BASE >> PAGE_SHIFT) &&
        ppn < ((PSRAM_BASE + (1u << MEGAPAGE_SHIFT)) >> PAGE_SHIFT))
        return !user;
    return is_context_ram(ppn);
}

unsigned sv32_walk(unsigned satp, unsigned sstatus, unsigned user, unsigned va,
                   unsigned access_type, unsigned *translation)
{
    unsigned access_fault = access_type == SV32_FETCH ? TRAP_FETCH_ACCESS_FAULT
                          : access_type == SV32_LOAD  ? TRAP_LOAD_ACCESS_FAULT
                                                       : TRAP_STORE_AMO_ACCESS_FAULT;
    unsigned page_fault = access_type == SV32_FETCH ? TRAP_FETCH_PAGE_FAULT
                        : access_type == SV32_LOAD  ? TRAP_LOAD_PAGE_FAULT
                                                     : TRAP_STORE_AMO_PAGE_FAULT;
    unsigned ppn = va >> PAGE_SHIFT;
    unsigned perm = TLB_X | TLB_R | TLB_W;

    if (satp >> SATP_MODE_SHIFT) {
        ppn = satp & SATP_PPN_MASK;
        unsigned level = ROOT_LEVEL;
        for (;;) {
            if (!is_context_ram(ppn))
                return access_fault;

            unsigned index = level ? va >> MEGAPAGE_SHIFT : (va >> PAGE_SHIFT) & VPN_MASK;
            volatile unsigned *slot = (volatile unsigned *)(ppn << PAGE_SHIFT) + index;
            unsigned pte = *slot;
            if (!(pte & PTE_V) || (pte & (PTE_R | PTE_W)) == PTE_W)
                return page_fault;

            if (!(pte & (PTE_R | PTE_X))) {
                if (!level || (pte & (PTE_U | PTE_A | PTE_D)))
                    return page_fault;
                ppn = pte >> PTE_PPN_SHIFT;
                level = LAST_LEVEL;
                continue;
            }

            unsigned leaf = pte >> PTE_PPN_SHIFT;
            if (level) {
                if (leaf & VPN_MASK)
                    return page_fault;
                leaf |= (va >> PAGE_SHIFT) & VPN_MASK;
            }

            unsigned exec = (pte & PTE_X) ? TLB_X : 0;
            perm = exec | (pte & (PTE_R | PTE_W));
            if (exec && (sstatus & SSTATUS_MXR))
                perm |= TLB_R;
            if (user) {
                if (!(pte & PTE_U))
                    return page_fault;
            } else if (pte & PTE_U) {
                if (!(sstatus & SSTATUS_SUM))
                    return page_fault;
                perm &= ~(unsigned)TLB_X;
            }
            if (!(perm & (1u << access_type)))
                return page_fault;

            if (access_type == SV32_STORE && !is_context_ram(leaf))
                return access_fault;

            unsigned updated = pte | PTE_A | (access_type == SV32_STORE ? PTE_D : 0);
            if (updated != pte) {
                if (*slot != pte)
                    continue;
                *slot = updated;
            }

            if (!(updated & PTE_D))
                perm &= ~(unsigned)TLB_W;
            if (level && can_cache_megapage(leaf, user))
                perm |= TLB_MEGA;
            ppn = leaf;
            break;
        }
    } else if (user && !is_context_ram(ppn)) {
        return access_fault;
    }

    // Ordinary RAM needs no NOR aperture checks after permission and A/D checks.
    if (is_context_ram(ppn)) {
        *translation = (ppn << PAGE_SHIFT) | perm;
        return 0;
    }
    unsigned read_only = ppn >= (romfs_base >> PAGE_SHIFT) && ppn < (romfs_end >> PAGE_SHIFT);
    unsigned overlay = ppn >= (PSRAM_BASE >> PAGE_SHIFT) && ppn < (SV32_RAM_BASE >> PAGE_SHIFT);
    if (overlay) {
        if (user || access_type == SV32_STORE)
            return access_fault;

        if (!(perm & TLB_MEGA))
            perm &= ~(unsigned)TLB_W;
    } else if (read_only) {
        if (access_type != SV32_LOAD)
            return access_fault;
        perm = TLB_R;
    } else {
        return access_fault;
    }
    *translation = (ppn << PAGE_SHIFT) | perm;
    return 0;
}

// KianV Angstroem
// Copyright (c) 2026 Hirosh Dabui
// SPDX-License-Identifier: Apache-2.0

    addi t0, t0, -OPCODE_OP
    bnez t0, .Ltrap_slow
    // Each shift also positions the next instruction field.
    srli a2, x31, FUNCT3_SHIFT
    srli t1, a2, RS2_SHIFT - SU_GPR_SLOT_SHIFT - FUNCT3_SHIFT
    srli t0, t1, FUNCT7_SHIFT - RS2_SHIFT + SU_GPR_SLOT_SHIFT
    addi t0, t0, -1       // RV32M funct7
    bnez t0, .Ltrap_slow
    la t2, .Lread_su_gpr_table
    andi t0, a2, GPR_MASK << SU_GPR_SLOT_SHIFT
    add t0, t0, t2
    jalr t0
    mv t0, a0
    andi t1, t1, GPR_MASK << SU_GPR_SLOT_SHIFT
    add t1, t1, t2
    jalr t1
    mv t1, a0

    andi a2, a2, 7
    li a1, 0
    li t2, 4
    bgeu a2, t2, .Ldivide_or_remainder
    beqz t0, .Lwrite_rd
    beqz t1, .Lwrite_rd

    xor t2, t0, t1
    li t3, 3
    bne a2, t3, .Lcorrect_unsigned_rhs
    bgez t0, .Lcorrect_unsigned_rhs
    mv a1, t1
.Lcorrect_unsigned_rhs:
    bgez t1, .Lmul_abs_lhs
    li t3, 2
    bltu a2, t3, .Lmul_abs_lhs
    add a1, a1, t0
.Lmul_abs_lhs:
    bgez t0, .Lmul_abs_rhs
    neg t0, t0
.Lmul_abs_rhs:
    bgez t1, .Lmul_order_operands
    neg t1, t1
.Lmul_order_operands:
    bgeu t0, t1, .Lmul_extend
    mv t3, t0
    mv t0, t1
    mv t1, t3
.Lmul_extend:
    li t3, 0
    bgez t2, .Lmul_select_word
    neg t0, t0
    li t3, -1
.Lmul_select_word:
    beqz a2, .Lmultiply_low_word

    li a3, 0
.Lmultiply_high_word:
    andi t2, t1, 1
    beqz t2, .Lmul_high_advance
    add a3, a3, t0
    sltu t2, a3, t0
    add a1, a1, t3
    add a1, a1, t2
.Lmul_high_advance:
    srli t1, t1, 1
    beqz t1, .Lwrite_rd
    slt t2, t0, zero
    add t3, t3, t3
    add t3, t3, t2
    add t0, t0, t0
    j .Lmultiply_high_word
.Lmultiply_low_word:
    andi t2, t1, 1
    beqz t2, .Lmul_low_advance
    add a1, a1, t0
.Lmul_low_advance:
    srli t1, t1, 1
    add t0, t0, t0
    bnez t1, .Lmultiply_low_word
    j .Lwrite_rd

.Ldivide_or_remainder:
    andi a5, a2, 2
    bnez t1, .Ldivision_signs
    mv a1, t0
    bnez a5, .Lwrite_rd
    li a1, -1
    j .Lwrite_rd

.Ldivision_signs:
    li a3, 0
    li a4, 0
    andi t2, a2, 1
    bnez t2, .Ldivide_magnitudes
    mv a3, t0
    xor a4, t0, t1
    bgez t0, .Ldiv_abs_rhs
    neg t0, t0
.Ldiv_abs_rhs:
    bgez t1, .Ldivide_magnitudes
    neg t1, t1
.Ldivide_magnitudes:
    bltu t0, t1, .Lselect_division_result
    li t2, 1
    bne t1, t2, .Lprepare_divisor
    mv a1, t0
    li t0, 0
    j .Lselect_division_result

.Lprepare_divisor:
    srli t3, t0, 1
    li t2, 0
.Lalign_divisor:
    bltu t3, t1, .Lquotient_bit
    add t1, t1, t1
    addi t2, t2, 1
    j .Lalign_divisor
.Lquotient_bit:
    add a1, a1, a1
    bltu t0, t1, .Ldiv_next_bit
    sub t0, t0, t1
    addi a1, a1, 1
.Ldiv_next_bit:
    srli t1, t1, 1
    addi t2, t2, -1
    bgez t2, .Lquotient_bit
.Lselect_division_result:
    beqz a5, .Lapply_result_sign
    mv a1, t0
    mv a4, a3
.Lapply_result_sign:
    bgez a4, .Lwrite_rd
    neg a1, a1

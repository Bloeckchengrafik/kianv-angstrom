// KianV Angstroem
// Copyright (c) 2026 Hirosh Dabui
// SPDX-License-Identifier: Apache-2.0

module register_file #(
    parameter int WIDTH = 8
) (
    input logic clk_i,
    input logic [5:0] rs_i,
    input logic [5:0] rd_i,
    input logic [kianv_angstrom_pkg::BIT_INDEX_WIDTH-1:0] read_bit_offset_i,
    input logic [kianv_angstrom_pkg::BIT_INDEX_WIDTH-1:0] write_bit_offset_i,
    input logic write_i,
    input logic [WIDTH-1:0] wdata_i,
    output logic [WIDTH-1:0] rdata_o
);

  localparam int REG_COUNT = 2 * kianv_angstrom_pkg::GPRS_PER_BANK;
  localparam int SLICES_PER_REG = kianv_angstrom_pkg::XLEN / WIDTH;
  localparam int ADDR_BITS = $clog2(REG_COUNT * SLICES_PER_REG);
  localparam int BIT_TO_SLICE_SHIFT = $clog2(WIDTH);

  logic [ADDR_BITS-1:0] read_addr;
  logic [ADDR_BITS-1:0] write_addr;
  assign read_addr  = ADDR_BITS'({rs_i, read_bit_offset_i} >> BIT_TO_SLICE_SHIFT);
  assign write_addr = ADDR_BITS'({rd_i, write_bit_offset_i} >> BIT_TO_SLICE_SHIFT);
  logic [WIDTH-1:0] read_data;
  logic read_zero;

  sram_1r1w #(
      .WIDTH(WIDTH),
      .DEPTH(REG_COUNT * SLICES_PER_REG)
  ) storage (
      .clk_i(clk_i),
      .read_i(1'b1),
      .write_i(write_i && rd_i[4:0] != 0),
      .read_addr_i(read_addr),
      .write_addr_i(write_addr),
      .wdata_i(wdata_i),
      .rdata_o(read_data)
  );

  always_ff @(posedge clk_i) read_zero <= rs_i[4:0] == 0;
  assign rdata_o = read_zero ? 0 : read_data;

endmodule

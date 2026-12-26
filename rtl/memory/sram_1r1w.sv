// KianV Angstroem
// Copyright (c) 2026 Hirosh Dabui
// SPDX-License-Identifier: Apache-2.0

module sram_1r1w #(
    parameter integer WIDTH = 8,
    parameter integer DEPTH = 256,
    parameter integer LANES = 1,
    localparam integer ADDR_BITS = $clog2(DEPTH),
    localparam integer LANE_WIDTH = WIDTH / LANES
) (
    input logic clk_i,
    input logic read_i,
    input logic [LANES-1:0] write_i,
    input logic [ADDR_BITS-1:0] read_addr_i,
    input logic [ADDR_BITS-1:0] write_addr_i,
    input logic [WIDTH-1:0] wdata_i,
    output logic [WIDTH-1:0] rdata_o
);
  if (WIDTH % LANES != 0) begin : invalid_lanes
    initial $fatal(1, "SRAM width must be a multiple of the lane count");
  end

  (* ram_style = "block", no_rw_check *) logic [WIDTH-1:0] mem[0:DEPTH-1];
  always_ff @(posedge clk_i) begin
    if (read_i) rdata_o <= mem[read_addr_i];
    for (int n = 0; n < LANES; n++) begin
      if (write_i[n])
        mem[write_addr_i][n*LANE_WIDTH+:LANE_WIDTH] <= wdata_i[n*LANE_WIDTH+:LANE_WIDTH];
    end
  end
endmodule

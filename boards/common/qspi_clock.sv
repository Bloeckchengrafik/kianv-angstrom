// KianV Angstroem
// Copyright (c) 2026 Hirosh Dabui
// SPDX-License-Identifier: Apache-2.0

module qspi_clock (
    input  logic clk_i,
    input  logic enable_i,
    output logic sclk_o
);
`ifdef ICE40_SCLK_IO
  localparam logic [5:0] DDR_OUTPUT = 6'b010000;
  SB_IO #(
      .PIN_TYPE(DDR_OUTPUT)
  ) clock_pad (
      .PACKAGE_PIN(sclk_o),
      .OUTPUT_CLK(clk_i),
      .CLOCK_ENABLE(1'b1),
      .D_OUT_0(1'b0),
      .D_OUT_1(enable_i)
  );
`else
  assign sclk_o = ~clk_i & enable_i;
`endif
endmodule

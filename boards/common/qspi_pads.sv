// KianV Angstroem
// Copyright (c) 2026 Hirosh Dabui
// SPDX-License-Identifier: Apache-2.0

module qspi_pads (
    input logic clk_i,
    input logic reset_n_i,
    input logic sclk_en_i,
    output logic sclk_o,
    input logic [3:0] select_n_i,
    input logic [3:0] dq_out_i,
    input logic [3:0] dq_oe_i,
    output logic [3:0] cs_n_o,
    output logic [3:0] dq_in_o,
    inout wire [3:0] dq_io
);
  localparam logic [5:0] TRISTATE_PAD = 6'b101001;
  qspi_clock clock_output (
      .clk_i(clk_i),
      .enable_i(sclk_en_i),
      .sclk_o(sclk_o)
  );

  always_ff @(posedge clk_i) cs_n_o <= reset_n_i ? select_n_i : 4'hf;
  for (genvar pin = 0; pin < 4; pin++) begin : pads
    logic drive, value;
    always_ff @(posedge clk_i) begin
      drive <= dq_oe_i[pin];
      value <= dq_out_i[pin];
    end
`ifdef ICE40_SCLK_IO
    SB_IO #(
        .PIN_TYPE(TRISTATE_PAD)
    ) io (
        .PACKAGE_PIN(dq_io[pin]),
        .D_OUT_0(value),
        .OUTPUT_ENABLE(drive),
        .D_IN_0(dq_in_o[pin])
    );
`else
    assign dq_io[pin]   = drive ? value : 1'bz;
    assign dq_in_o[pin] = dq_io[pin];
`endif
  end
endmodule

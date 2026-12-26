// KianV Angstroem
// Copyright (c) 2026 Hirosh Dabui
// SPDX-License-Identifier: Apache-2.0

module icesugar_nano_programmer (
    input  logic clk_i, rx_i,
    output logic tx_o, sclk_o,
    output logic [2:0] cs_n_o,
    inout  wire [3:0] dq_io
);
  logic [2:0] release_pipe = '0;
  always_ff @(posedge clk_i) release_pipe <= {release_pipe[1:0], 1'b1};

  nor_bridge #(.BIT_CLOCKS(64), .WATCHDOG(3_600_000)) bridge (
      .clk_i(clk_i),
      .reset_n_i(&release_pipe),
      .rx_i(rx_i),
      .tx_o(tx_o),
      .sclk_o(sclk_o),
      .cs_n_o(cs_n_o),
      .dq_io(dq_io)
  );
endmodule

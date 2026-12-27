// KianV Angstroem
// Copyright (c) 2026 Hirosh Dabui
// SPDX-License-Identifier: Apache-2.0

`include "board_profile.svh"

`default_nettype none
module icesugar_nano_top (
    input logic clk_i, rx_i, config_miso_i,
    output logic tx_o, halted_o,
    output logic sclk_o, config_cs_n_o, config_sclk_o, config_mosi_o,
    output logic [2:0] cs_n_o,
    inout wire [3:0] dq_io
);
  // The iCELink MCO drives D1 directly.
  localparam int CLK_HZ = `KIANV_BOARD_CLK_HZ;
  localparam int UART_BAUD = `KIANV_BOARD_UART_BAUD;
  localparam int MTIME_TAP_BIT = 15;

  // Shift in reset release on power-up and repeat it on SBI warm reboot.
  logic [2:0] release_pipe = '0;
  logic reboot_req;
  always_ff @(posedge clk_i) begin
    if (reboot_req) release_pipe <= '0;
    else release_pipe <= {release_pipe[1:0], 1'b1};
  end
  wire reset_n = &release_pipe;

  logic sclk_en, unused_cs_n;
  logic [3:0] select_n, dq_in, dq_out, dq_oe;
  memory_if mem();
  kianv_angstrom_soc #(
      .CLK_HZ(CLK_HZ),
      .UART_BAUD(UART_BAUD),
      .MTIME_TAP_BIT(MTIME_TAP_BIT),
      .DATAPATH_WIDTH(`KIANV_BOARD_DATAPATH_WIDTH),
      .UART_BASE(`KIANV_BOARD_UART_BASE),
      .MTIMECMP_BASE(`KIANV_BOARD_MTIMECMP_BASE),
      .MTIME_BASE(`KIANV_BOARD_MTIME_BASE),
      .RAM_BASE(`KIANV_BOARD_RAM_BASE),
      .NOR_BASE(`KIANV_BOARD_NOR_BASE)
  ) system (
      .clk_i(clk_i),
      .reset_n_i(reset_n),
      .rx_i(rx_i),
      .tx_o(tx_o),
      .halted_o(halted_o),
      .reboot_req_o(reboot_req),
      .mtime_tap_o(),
      .config_miso_i(config_miso_i),
      .config_cs_n_o(config_cs_n_o),
      .config_sclk_o(config_sclk_o),
      .config_mosi_o(config_mosi_o),
      .mem(mem)
  );

  qspi_memory_controller #(
      .RAM_QPI(1),
      .NOR_QPI(1),
      .REGISTER_DQ(1),
      .POWERUP_CYCLES(0)
  ) memory_controller (
      .clk_i(clk_i),
      .reset_n_i(mem.reset_n),
      .valid_i(mem.valid),
      .addr_i(mem.addr),
      .wdata_i(mem.wdata),
      .wstrb_i(mem.wstrb),
      .burst_words_minus_one_i(mem.burst_words_minus_one),
      .ready_o(mem.ready),
      .rdata_o(),
      .nibble_valid_o(mem.nibble_valid),
      .nibble_index_o(mem.nibble_index),

      .sclk_en_o(sclk_en),
      .cs_n_o(select_n),
      .dq_i(dq_in),
      .dq_o(dq_out),
      .dq_oe_o(dq_oe)
  );

  assign mem.nibble_data = dq_in;

  qspi_pads pins (
      .clk_i(clk_i),
      .reset_n_i(reset_n),
      .sclk_en_i(sclk_en),
      .sclk_o(sclk_o),
      .select_n_i(select_n),
      .cs_n_o({unused_cs_n, cs_n_o}),
      .dq_out_i(dq_out),
      .dq_oe_i(dq_oe),
      .dq_in_o(dq_in),
      .dq_io(dq_io)
  );
endmodule
`default_nettype wire

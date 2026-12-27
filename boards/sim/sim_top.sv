// KianV Angstroem
// Copyright (c) 2026 Hirosh Dabui
// SPDX-License-Identifier: Apache-2.0

`include "board_profile.svh"

`default_nettype none
module sim_top #(
    parameter integer CLK_HZ = `KIANV_BOARD_CLK_HZ,
    parameter integer DATAPATH_WIDTH = `KIANV_BOARD_DATAPATH_WIDTH,
    parameter integer RAM_BYTES = 16 * 1024 * 1024,
    parameter integer NOR_BYTES = 8 * 1024 * 1024
) (
    input logic clk_i,
    input logic rx_i,
    output logic tx_o,
    output logic halted_o,
    output logic reboot_req_o
);
  localparam int UART_BAUD = `KIANV_BOARD_UART_BAUD;
  localparam int MTIME_TAP_BIT = 15;

  // Shift in reset release on power-up and repeat it on SBI warm reboot.
  logic [2:0] release_pipe = '0;
  always_ff @(posedge clk_i) begin
    if (reboot_req_o) release_pipe <= '0;
    else release_pipe <= {release_pipe[1:0], 1'b1};
  end
  wire reset_n = &release_pipe;

  logic sclk_en, unused_cs_n;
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
      .reboot_req_o(reboot_req_o),
      .mtime_tap_o(),
      .config_miso_i(1'b1),
      .config_cs_n_o(),
      .config_sclk_o(),
      .config_mosi_o(),
      .mem(mem)
  );

  sim_memory_controller #(
      .RAM_BYTES(RAM_BYTES),
      .NOR_BYTES(NOR_BYTES)
  ) memory_controller (
      .clk_i(clk_i),
      .mem(mem)
  );
endmodule
`default_nettype wire

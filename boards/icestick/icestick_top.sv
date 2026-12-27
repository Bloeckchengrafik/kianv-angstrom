// KianV Angstroem
// Copyright (c) 2026 Hirosh Dabui
// SPDX-License-Identifier: Apache-2.0

`include "board_profile.svh"

`default_nettype none
module icestick_top #(
    parameter integer CLK_HZ = `KIANV_BOARD_CLK_HZ,
    parameter integer DATAPATH_WIDTH = `KIANV_BOARD_DATAPATH_WIDTH
) (
    input logic clk12_i,
    input logic rx_i,
    output logic tx_o,
    output logic halted_o,
    output logic [1:0] uart_led_o,
    output logic [1:0] unused_led_o,
    output logic sclk_o,
    output logic [2:0] cs_n_o,
    input logic config_miso_i,
    output logic config_cs_n_o,
    output logic config_sclk_o,
    output logic config_mosi_o,
    inout wire [3:0] dq_io
);
  logic clk, locked, reboot_req;
  localparam int REF_HZ = 12_000_000;
  localparam int OUTPUT_DIV_LOG2 = 4;
  localparam int PLL_STEP_HZ = REF_HZ / (1 << OUTPUT_DIV_LOG2);
  if (CLK_HZ % PLL_STEP_HZ != 0) begin : invalid_clock
    initial $fatal(1, "CLK_HZ must be an exact PLL step for the UART divider");
  end
  SB_PLL40_CORE #(
      .FEEDBACK_PATH("SIMPLE"),
      .DIVR(4'd0),
      .DIVF(7'(CLK_HZ / PLL_STEP_HZ - 1)),
      .DIVQ(3'(OUTPUT_DIV_LOG2)),
      .FILTER_RANGE(3'd1)
  ) pll (
      .REFERENCECLK(clk12_i),
      .PLLOUTGLOBAL(clk),
      .LOCK(locked),
      .RESETB(1'b1),
      .BYPASS(1'b0)
  );

  logic [2:0] release_pipe = 0;
  always_ff @(posedge clk)
    if (reboot_req) release_pipe <= 0;
    else release_pipe <= {release_pipe[1:0], locked};
  wire  reset_n = &release_pipe;
  logic unused_cs_n;
  logic sclk_en, mtime_tap;
  logic [3:0] select_n, dq_in, dq_out, dq_oe;
  memory_if mem();
  kianv_angstrom_soc #(
      .CLK_HZ(CLK_HZ),
      .DATAPATH_WIDTH(DATAPATH_WIDTH),
      .UART_BAUD(`KIANV_BOARD_UART_BAUD),
      .UART_BASE(`KIANV_BOARD_UART_BASE),
      .MTIMECMP_BASE(`KIANV_BOARD_MTIMECMP_BASE),
      .MTIME_BASE(`KIANV_BOARD_MTIME_BASE),
      .RAM_BASE(`KIANV_BOARD_RAM_BASE),
      .NOR_BASE(`KIANV_BOARD_NOR_BASE)
  ) system (
      .clk_i(clk),
      .reset_n_i(reset_n),
      .rx_i(rx_i),
      .tx_o(tx_o),
      .halted_o(halted_o),
      .reboot_req_o(reboot_req),
      .mtime_tap_o(mtime_tap),
      .config_miso_i(config_miso_i),
      .config_cs_n_o(config_cs_n_o),
      .config_sclk_o(config_sclk_o),
      .config_mosi_o(config_mosi_o),
      .mem(mem)
  );

  uart_activity_leds uart_leds (
      .clk_i(clk),
      .reset_n_i(reset_n),
      .rx_i(rx_i),
      .tx_i(tx_o),
      .timebase_i(mtime_tap),
      .uart_led_o(uart_led_o)
  );

  assign unused_led_o = '0;

  qspi_memory_controller #(
      .RAM_QPI(1),
      .NOR_QPI(1),
      .REGISTER_DQ(1),
      .POWERUP_CYCLES(0)
  ) memory_controller (
      .clk_i(clk),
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
      .clk_i(clk),
      .reset_n_i(reset_n),
      .sclk_en_i(sclk_en),
      .sclk_o(sclk_o),
      .select_n_i(select_n),
      .cs_n_o({unused_cs_n, cs_n_o}),
      .dq_in_o(dq_in),
      .dq_out_i(dq_out),
      .dq_oe_i(dq_oe),
      .dq_io(dq_io)
  );
endmodule
`default_nettype wire

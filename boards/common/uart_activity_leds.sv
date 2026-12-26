// KianV Angstroem
// Copyright (c) 2026 Hirosh Dabui
// SPDX-License-Identifier: Apache-2.0

module uart_activity_leds (
    input logic clk_i,
    reset_n_i,
    input logic rx_i,
    tx_i,
    timebase_i,
    output logic [1:0] uart_led_o
);

  logic rx_led_meta, rx_led_sync;
  always_ff @(posedge clk_i) begin
    rx_led_meta <= rx_i;
    rx_led_sync <= rx_led_meta;
  end

  logic previous_timebase_bit;
  logic [1:0] uart_activity, displayed_activity;
  wire [1:0] uart_active = ~{rx_led_sync, tx_i};
  wire led_window_start = timebase_i && !previous_timebase_bit;
  assign uart_led_o = previous_timebase_bit ? displayed_activity : '0;

  always_ff @(posedge clk_i) begin
    previous_timebase_bit <= timebase_i;
    if (!reset_n_i) begin
      uart_activity <= '0;
      displayed_activity <= '0;
    end else if (led_window_start) begin
      displayed_activity <= uart_activity;
      uart_activity <= uart_active;
    end else begin
      uart_activity <= uart_activity | uart_active;
    end
  end

endmodule

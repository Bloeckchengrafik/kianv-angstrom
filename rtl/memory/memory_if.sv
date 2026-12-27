// KianV Angstroem
// Copyright (c) 2026 Hirosh Dabui
// SPDX-License-Identifier: Apache-2.0

`default_nettype none
interface memory_if;
  logic        reset_n;
  logic        valid;
  logic [24:0] addr;
  logic [31:0] wdata;
  logic [3:0]  wstrb;
  logic [2:0]  burst_words_minus_one;

  logic        ready;
  logic        nibble_valid;
  logic [2:0]  nibble_index;
  logic [3:0]  nibble_data;

  modport host (
      output reset_n, valid, addr, wdata, wstrb,
             burst_words_minus_one,
      input  ready, nibble_valid,
             nibble_index, nibble_data
  );

  modport device (
      input  reset_n, valid, addr, wdata, wstrb,
             burst_words_minus_one,
      output ready, nibble_valid,
             nibble_index, nibble_data
  );

endinterface
`default_nettype wire

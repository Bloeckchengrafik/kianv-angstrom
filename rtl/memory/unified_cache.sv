// KianV Angstroem
// Copyright (c) 2026 Hirosh Dabui
// SPDX-License-Identifier: Apache-2.0

module unified_cache #(
    parameter integer LINE_BYTES = 32
) (
    input logic clk_i,
    input logic reset_n_i,
    input logic valid_i,
    input logic [24:0] addr_i,
    input logic [3:0] wstrb_i,
    output logic ready_o,
    output logic [31:0] rdata_o,
    output logic mem_valid_o,
    output logic [24:0] mem_addr_o,
    output logic [2:0] burst_words_minus_one_o,
    input logic mem_ready_i,
    input logic nibble_valid_i,
    input logic [2:0] nibble_index_i,
    input logic [3:0] dq_i
);

  localparam logic [2:0] LAST_NIBBLE = 3'd6;
  localparam integer LINE_BITS = $clog2(LINE_BYTES);
  localparam integer LAST_WORD = LINE_BYTES / 4 - 1;
  typedef enum logic [2:0] {
    INVALIDATE_ALL,
    IDLE,
    LOOKUP,
    FILL,
    WRITE_THROUGH
  } state_t;
  state_t state;
  logic [2:0] word_in_line;

  localparam integer CACHE_BYTES = 4096;
  localparam integer BANK_BITS = $clog2(CACHE_BYTES);
  localparam integer ROW_BITS = BANK_BITS - 2;
  localparam integer TAG_BITS = 25 - BANK_BITS;
  wire [BANK_BITS-LINE_BITS-1:0] line_index = addr_i[BANK_BITS-1:LINE_BITS];

  wire [ROW_BITS-1:0] write_index = {line_index, {(LINE_BITS - 2) {1'b0}}} | ROW_BITS'(word_in_line);
  wire [ROW_BITS-1:0] read_index = addr_i[BANK_BITS-1:2];
  logic [BANK_BITS-LINE_BITS-1:0] clear_index;
  wire write = |wstrb_i;
  logic hit;
  wire word_complete = nibble_valid_i && nibble_index_i == LAST_NIBBLE;
  wire finish_fill = state == FILL && word_complete && word_in_line == 3'(LAST_WORD);
  wire invalidate = state == LOOKUP && write && hit;
  logic [TAG_BITS-1:0] tag;
  logic tag_valid;
  assign hit = tag_valid && tag == addr_i[24:BANK_BITS];

  sram_1r1w #(
      .WIDTH(TAG_BITS + 1),
      .DEPTH(CACHE_BYTES / LINE_BYTES)
  ) tags (
      .clk_i(clk_i),
      .read_i(1'b1),
      .write_i(state == INVALIDATE_ALL || invalidate || finish_fill),
      .read_addr_i(line_index),
      .write_addr_i(state == INVALIDATE_ALL ? clear_index : line_index),
      .wdata_i({finish_fill, addr_i[24:BANK_BITS]}),
      .rdata_o({tag_valid, tag})
  );

  for (genvar n = 0; n < 8; n = n + 1) begin : lane
    localparam integer LANE = n;
    logic [3:0] value;
    assign rdata_o[4*LANE+:4] = value;
    sram_1r1w #(
        .WIDTH(4),
        .DEPTH(CACHE_BYTES / 4)
    ) data (
        .clk_i(clk_i),
        .read_i(1'b1),
        .write_i(nibble_valid_i && nibble_index_i == 3'(LANE)),
        .read_addr_i(read_index),
        .write_addr_i(write_index),
        .wdata_i(dq_i),
        .rdata_o(value)
    );
  end

  assign mem_valid_o = state == FILL || state == WRITE_THROUGH;
  assign mem_addr_o = write ? addr_i : {addr_i[24:LINE_BITS], {LINE_BITS{1'b0}}};
  assign burst_words_minus_one_o = 3'(LAST_WORD);
  assign ready_o = (state == LOOKUP && !write && hit) || (state == WRITE_THROUGH && mem_ready_i);
  always_ff @(posedge clk_i) begin
    if (!reset_n_i) begin
      state <= INVALIDATE_ALL;
      clear_index <= 0;
    end else
      case (state)
        INVALIDATE_ALL: begin
          clear_index <= clear_index + 1'b1;
          if (&clear_index) state <= IDLE;
        end
        IDLE: begin
          if (valid_i) begin
            word_in_line <= 0;
            state <= LOOKUP;
          end
        end
        LOOKUP: begin
          if (write) state <= WRITE_THROUGH;
          else if (hit) state <= IDLE;
          else state <= FILL;
        end
        WRITE_THROUGH: if (mem_ready_i) state <= IDLE;
        FILL: begin
          if (word_complete) begin
            if (finish_fill) state <= IDLE;
            word_in_line <= word_in_line + 1'b1;
          end
        end
        default: state <= INVALIDATE_ALL;
      endcase
  end

  if (LINE_BYTES < 4 || LINE_BYTES > 32 || (LINE_BYTES & (LINE_BYTES-1)) != 0) begin : invalid_line
    initial $fatal(1, "LINE_BYTES must be 4, 8, 16 or 32");
  end
endmodule

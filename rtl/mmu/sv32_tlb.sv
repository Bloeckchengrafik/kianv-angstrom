// KianV Angstroem
// Copyright (c) 2026 Hirosh Dabui
// SPDX-License-Identifier: Apache-2.0

module sv32_tlb (
    input logic clk_i,
    input logic reset_n_i,
    input logic valid_i,
    input logic consume_i,
    input logic translate_i,
    input logic [31:0] vaddr_i,
    input logic [1:0] access_type_i,
    output logic ready_o,
    output logic miss_o,
    output logic [31:0] paddr_o,
    input logic flush_i,
    input logic fill_i,
    input logic fill_megapage_i,
    input logic fill_instruction_i,
    input logic stage_vpn_i,
    input logic [19:0] fill_vpn_i,
    input logic [19:0] fill_ppn_i,
    input logic [2:0] fill_permissions_i
);
  localparam logic [1:0] FETCH = 2'd0;
  localparam integer ITLB_ENTRIES = 128;
  localparam integer DTLB_ENTRIES = ITLB_ENTRIES;
  localparam integer TLB_ENTRIES = ITLB_ENTRIES + DTLB_ENTRIES;

  localparam int PAGE_BITS = 12;
  localparam int ROW_BITS = $clog2(ITLB_ENTRIES);
  localparam int TAG_LSB = PAGE_BITS + ROW_BITS;
  localparam int TAG_BITS = 32 - TAG_LSB;
  localparam int STAGED_BITS = 16 - ROW_BITS;

  typedef enum logic {
    DTLB = 1'b0,
    ITLB = 1'b1
  } tlb_bank_t;
  typedef struct packed {
    tlb_bank_t bank;
    logic [ROW_BITS-1:0] row;
  } tlb_index_t;

  wire tlb_index_t lookup_index = {access_type_i == FETCH, vaddr_i[TAG_LSB-1:PAGE_BITS]};
  wire tlb_index_t fill_index = {fill_instruction_i, fill_vpn_i[ROW_BITS-1:0]};
  logic [$clog2(TLB_ENTRIES)-1:0] write_index;
  logic clearing, probe_pending;
  logic [TAG_BITS-1:0] tag;
  logic [19:0] ppn;
  logic [2:0] permissions;
  logic megapage;

  always_ff @(posedge clk_i) begin
    if (!reset_n_i || flush_i) begin
      clearing <= 1;
      write_index <= 0;
      probe_pending <= 0;
    end else begin

      if (clearing) begin
        write_index <= write_index + 1'b1;
        if (&write_index) clearing <= 0;
      end else if (stage_vpn_i) write_index <= fill_index;
      probe_pending <= valid_i && translate_i && !clearing && !(ready_o && consume_i);
    end
  end

  sram_1r1w #(
      .WIDTH(STAGED_BITS),
      .DEPTH(TLB_ENTRIES)
  ) vpn_low (
      .clk_i(clk_i),
      .read_i(1'b1),
      .write_i(stage_vpn_i),
      .read_addr_i(lookup_index),
      .write_addr_i(fill_index),
      .wdata_i(fill_vpn_i[15:ROW_BITS]),
      .rdata_o(tag[STAGED_BITS-1:0])
  );

  sram_1r1w #(
      .WIDTH(28),
      .DEPTH(TLB_ENTRIES)
  ) entries (
      .clk_i(clk_i),
      .read_i(1'b1),
      .write_i(clearing || fill_i),
      .read_addr_i(lookup_index),
      .write_addr_i(write_index),
      .wdata_i({
        fill_vpn_i[19:16], fill_ppn_i, fill_megapage_i, clearing ? 3'b0 : fill_permissions_i
      }),
      .rdata_o({tag[TAG_BITS-1:STAGED_BITS], ppn, megapage, permissions})
  );

  wire [3:0] allowed = {1'b0, permissions};
  assign ready_o = valid_i && (!translate_i || (probe_pending && !flush_i));
  assign miss_o = ready_o && translate_i && (tag != vaddr_i[31:TAG_LSB] || !allowed[access_type_i]);

  assign paddr_o = {
    translate_i ? ppn[19:10] : vaddr_i[31:22],
    translate_i && !megapage ? ppn[9:0] : vaddr_i[21:12],
    vaddr_i[11:0]
  };
endmodule

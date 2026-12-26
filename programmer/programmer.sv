// KianV Angstroem
// Copyright (c) 2026 Hirosh Dabui
// SPDX-License-Identifier: Apache-2.0

module programmer #(
    parameter integer CHIP = 2
) (
    input logic clk12_i,
    input logic rx_i,
    output logic tx_o,
    output logic halted_o,
    output logic sclk_o,
    output logic [2:0] cs_n_o,
    inout wire [3:0] dq_io
);
  localparam int NOR = 2;
  if (CHIP < 0 || CHIP > NOR) begin : invalid_chip
    initial $fatal(1, "CHIP selects PSRAM A (0), PSRAM B (1) or NOR (2)");
  end
  logic clk, locked;
  SB_PLL40_CORE #(
      .FEEDBACK_PATH("SIMPLE"),
      .DIVR(4'd0),
      .DIVF(7'd63),
      .DIVQ(3'd4),
      .FILTER_RANGE(3'd1)
  ) pll (
      .REFERENCECLK(clk12_i),
      .PLLOUTGLOBAL(clk),
      .LOCK(locked),
      .RESETB(1'b1),
      .BYPASS(1'b0)
  );
  logic [2:0] release_pipe = 0;
  always_ff @(posedge clk) release_pipe <= {release_pipe[1:0], locked};
  wire resetn = &release_pipe;
  logic [2:0] bridge_cs_n;
  nor_bridge #(
      .PSRAM(CHIP != NOR)
  ) bridge (
      .clk_i(clk),
      .reset_n_i(resetn),
      .rx_i(rx_i),
      .tx_o(tx_o),
      .sclk_o(sclk_o),
      .cs_n_o(bridge_cs_n),
      .dq_io(dq_io)
  );
  for (genvar pin = 0; pin < 3; pin = pin + 1)
    assign cs_n_o[pin] = pin == CHIP ? bridge_cs_n[2] : 1'b1;
  assign halted_o = !bridge_cs_n[2];
endmodule

module nor_bridge #(
    parameter integer WATCHDOG = 4800000,
    parameter integer BIT_CLOCKS = 16,
    parameter bit PSRAM = 0
) (
    input logic clk_i,
    input logic reset_n_i,
    input logic rx_i,
    output logic tx_o,
    output logic sclk_o,
    output logic [2:0] cs_n_o,
    inout wire [3:0] dq_io
);

  if (BIT_CLOCKS < 4 || (BIT_CLOCKS & (BIT_CLOCKS - 1)) != 0) begin : invalid_bit_clocks
    initial $fatal(1, "BIT_CLOCKS must be a power of two of at least four");
  end
  localparam int UART_FRAME_BITS = $clog2(10 * BIT_CLOCKS);
  localparam int UART_PHASE_BITS = $clog2(BIT_CLOCKS);
  localparam int SPI_CLOCKS = 8;
  localparam int SPI_PHASE_BITS = $clog2(SPI_CLOCKS);
  localparam logic [UART_FRAME_BITS-1:0] START_CENTER = UART_FRAME_BITS'(BIT_CLOCKS / 2);
  localparam logic [UART_FRAME_BITS-1:0] STOP_CENTER = UART_FRAME_BITS'(9 * BIT_CLOCKS) + START_CENTER;
  localparam logic [UART_FRAME_BITS-1:0] WAIT_IDLE = STOP_CENTER + 1;
  localparam logic [UART_FRAME_BITS-1:0] FRAME_LAST = UART_FRAME_BITS'(10 * BIT_CLOCKS - 1);
  localparam logic [7:0] ACK_BYTE = 8'h5a;
  localparam logic [7:0] EXIT_QPI = PSRAM ? 8'hf5 : 8'hff;
  localparam logic [5:0] QPI_LAST = 6'(2 * SPI_CLOCKS - 1);
  localparam logic [5:0] SPI_LAST = 6'(8 * SPI_CLOCKS - 1);

  logic rx_meta, rx_sync;
  logic [UART_FRAME_BITS-1:0] rx_age;
  logic [7:0] received;
  wire rx_valid = rx_age == STOP_CENTER && rx_sync;
  wire framing_error = rx_age == STOP_CENTER && !rx_sync;
  always_ff @(posedge clk_i) begin
    rx_meta <= !reset_n_i || rx_i;
    rx_sync <= !reset_n_i || rx_meta;
    if (!reset_n_i) rx_age <= 0;
    else
      case (rx_age)
        0: rx_age <= rx_sync ? 0 : 1;
        START_CENTER: rx_age <= rx_sync ? 0 : START_CENTER + 1'b1;
        STOP_CENTER, WAIT_IDLE: rx_age <= rx_sync ? 0 : WAIT_IDLE;
        default: begin
          rx_age <= rx_age + 1'b1;
          if (rx_age[UART_PHASE_BITS-1:0] == START_CENTER[UART_PHASE_BITS-1:0])
            received <= {rx_sync, received[7:1]};
        end
      endcase
  end

  typedef enum logic [3:0] {
    SYNC_K,
    SYNC_V,
    WRITE_LENGTH_LO,
    WRITE_LENGTH_HI,
    READ_LENGTH_LO,
    READ_LENGTH_HI,
    WRITE_RX,
    WRITE_SPI,
    READ_START,
    READ_TX,
    PROBE,
    ACK
  } state_t;
  state_t state;
  logic [15:0] writes_left, reads_left;
  logic [1:0] probe_index;
  logic selected, standalone_write;

  wire  [15:0] read_length = {received, reads_left[7:0]};

  logic [ 5:0] phase;
  logic [ 7:0] spi_shift;
  logic [ 7:0] mosi;
  logic busy, sample, quad_exit;
  wire start = (state == WRITE_RX && rx_valid) || state == READ_START;

  wire start_exit = state == WRITE_RX && standalone_write && received == EXIT_QPI;

  wire exit_bit = !PSRAM || phase[SPI_PHASE_BITS];
  assign cs_n_o   = {!selected, 2'b11};
  assign dq_io[3] = !quad_exit || exit_bit;
  assign dq_io[2] = 1'b1;
  assign dq_io[1] = quad_exit ? exit_bit : 1'bz;
  assign dq_io[0] = quad_exit || mosi[7];
  always_ff @(posedge clk_i) begin
    if (!reset_n_i) begin
      busy <= 0;
      quad_exit <= 0;
      sclk_o <= 0;
      mosi <= 8'hff;
    end else if (start) begin
      busy <= 1;
      quad_exit <= start_exit;
      phase <= start_exit ? QPI_LAST : SPI_LAST;
      mosi <= state == WRITE_RX ? received : 8'hff;
    end else if (busy) begin
      phase <= phase - 1'b1;
      if (phase[SPI_PHASE_BITS-2:0] == 0) begin
        sclk_o <= !sclk_o;
        if (!sclk_o) sample <= dq_io[1];
        else begin
          mosi <= {mosi[6:0], 1'b1};
          spi_shift <= {spi_shift[6:0], sample};
        end
      end
      if (phase == 0) begin
        busy <= 0;
        quad_exit <= 0;
      end
    end
  end

  localparam [31:0] VERSION = {"1", "0", "V", "K"};
  logic [8:0] frame;
  logic [UART_FRAME_BITS-1:0] tx_count;
  wire send = tx_count == 0 && (state == PROBE || state == ACK || (state == READ_TX && !busy));
  wire [7:0] reply = state == ACK ? ACK_BYTE :
                       state == PROBE ? VERSION[8*probe_index+:8] : spi_shift;
  assign tx_o = frame[0];
  always_ff @(posedge clk_i) begin
    if (!reset_n_i) begin
      frame <= '1;
      tx_count <= 0;
    end else if (send) begin
      frame <= {reply, 1'b0};
      tx_count <= FRAME_LAST;
    end else if (tx_count != 0) begin
      tx_count <= tx_count - 1'b1;
      if (tx_count[UART_PHASE_BITS-1:0] == 0) frame <= {1'b1, frame[8:1]};
    end
  end

  localparam integer TIMER_BITS = $clog2(WATCHDOG);
  logic [TIMER_BITS-1:0] idle;

  wire waiting_rx = state != SYNC_K && state <= WRITE_RX;
  wire timeout = idle == TIMER_BITS'(WATCHDOG - 1);
  always_ff @(posedge clk_i) begin
    if (!reset_n_i || !waiting_rx || rx_valid || timeout) idle <= 0;
    else idle <= idle + 1'b1;

    if (!reset_n_i || (waiting_rx && (framing_error || (timeout && !rx_valid)))) begin
      state <= SYNC_K;
      selected <= 0;
    end else
      case (state)
        SYNC_K: if (rx_valid && received == "K") state <= SYNC_V;
        SYNC_V: begin
          if (rx_valid) begin
            if (received == "V") state <= WRITE_LENGTH_LO;
            else if (received != "K") state <= SYNC_K;
          end
        end
        WRITE_LENGTH_LO: begin
          if (rx_valid) begin
            writes_left[7:0] <= received;
            state <= WRITE_LENGTH_HI;
          end
        end
        WRITE_LENGTH_HI: begin
          if (rx_valid) begin
            writes_left[15:8] <= received;
            state <= READ_LENGTH_LO;
          end
        end
        READ_LENGTH_LO: begin
          if (rx_valid) begin
            reads_left[7:0] <= received;
            state <= READ_LENGTH_HI;
          end
        end
        READ_LENGTH_HI: begin
          if (rx_valid) begin
            reads_left[15:8] <= received;
            standalone_write <= writes_left == 1 && read_length == 0;
            if (writes_left != 0 || read_length != 0) begin
              selected <= 1;
              state <= writes_left != 0 ? WRITE_RX : READ_START;
            end else begin
              state <= PROBE;
              probe_index <= 0;
            end
          end
        end
        WRITE_RX: if (rx_valid) state <= WRITE_SPI;
        WRITE_SPI: begin
          if (!busy) begin
            writes_left <= writes_left - 1'b1;
            if (writes_left != 1) state <= WRITE_RX;
            else if (reads_left != 0) state <= READ_START;
            else begin
              selected <= 0;
              state <= ACK;
            end
          end
        end
        READ_START: state <= READ_TX;
        READ_TX: begin
          if (send) begin
            reads_left <= reads_left - 1'b1;
            if (reads_left != 1) state <= READ_START;
            else begin
              selected <= 0;
              state <= ACK;
            end
          end
        end
        PROBE: begin
          if (send) begin
            probe_index <= probe_index + 1'b1;
            if (probe_index == 3) state <= ACK;
          end
        end
        ACK: if (send) state <= SYNC_K;
        default: begin
          selected <= 0;
          state <= SYNC_K;
        end
      endcase
  end
endmodule

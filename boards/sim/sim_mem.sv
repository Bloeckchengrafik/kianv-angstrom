`default_nettype none

module sim_memory_controller #(
    parameter integer RAM_BYTES = 16 * 1024 * 1024,
    parameter integer NOR_BYTES = 8 * 1024 * 1024
) (
    input logic clk_i,
    memory_if.device mem
);

  bit [7:0] ram [0:RAM_BYTES-1];
  bit [7:0] nor_mem [0:NOR_BYTES-1];

  string nor_path;
  integer fd, bytes_read;

  initial begin
    foreach (ram[i]) ram[i] = 0;
    foreach (nor_mem[i]) nor_mem[i] = 8'hff;

    if (!$value$plusargs("nor_mem=%s", nor_path))
      $fatal(1, "Specify +nor_mem=pmod-nor_mem.bin");

    fd = $fopen(nor_path, "rb");

    if (fd == 0)
      $fatal(1, "Cannot open NOR image: %s", nor_path);

    bytes_read = $fread(nor_mem, fd);
    $fclose(fd);

    $display("Loaded %0d bytes of NOR from %s",
             bytes_read, nor_path);
    $display("RAM: %0d bytes", RAM_BYTES);
  end

  typedef enum logic [1:0] {
    IDLE,
    READ_BURST,
    WRITE_ACK
  } state_t;

  state_t state;

  logic is_nor;
  int unsigned word_addr;
  logic [2:0] phase;
  logic [2:0] words_left;
  logic [7:0] read_byte;

  wire [31:0] request_addr = {
    8'b0, mem.addr[23:2], 2'b00
  };

  always_comb begin
    mem.ready        = 0;
    mem.nibble_valid = 0;
    mem.nibble_index = 0;
    mem.nibble_data  = 0;
    read_byte        = 0;

    if (mem.reset_n) begin
      case (state)
        READ_BURST: begin
          if (is_nor)
            read_byte = nor_mem[word_addr + int'(phase[2:1])];
          else
            read_byte = ram[word_addr + int'(phase[2:1])];

          // Lane order: 1, 0, 3, 2, 5, 4, 7, 6.
          mem.nibble_valid = 1;
          mem.nibble_index = phase ^ 3'b001;
          mem.nibble_data  = phase[0]
                            ? read_byte[3:0]
                            : read_byte[7:4];

          mem.ready = phase == 3'd7;
        end

        WRITE_ACK:
          mem.ready = 1;

        default: ;
      endcase
    end
  end

  always_ff @(posedge clk_i) begin
    if (!mem.reset_n) begin
      state      <= IDLE;
      phase      <= 0;
      word_addr  <= 0;
      words_left <= 0;
      is_nor     <= 0;
    end else begin
      case (state)
        IDLE: begin
          if (mem.valid) begin
            if (|mem.wstrb) begin
              if (mem.addr[24])
                $fatal(1, "Write to simulated NOR");

              if (request_addr + 4 > RAM_BYTES)
                $fatal(1, "RAM write out of bounds");

              for (int i = 0; i < 4; i++) begin
                if (mem.wstrb[i])
                  ram[request_addr + i] <= mem.wdata[i*8+:8];
              end

              state <= WRITE_ACK;
            end else begin
              if (request_addr
                  + 4 * (int'(mem.burst_words_minus_one) + 1)
                  > (mem.addr[24] ? NOR_BYTES : RAM_BYTES))
                $fatal(1, "Memory read out of bounds");

              is_nor     <= mem.addr[24];
              word_addr  <= request_addr;
              words_left <= mem.burst_words_minus_one;
              phase      <= 0;
              state      <= READ_BURST;
            end
          end
        end

        READ_BURST: begin
          phase <= phase + 1'b1;

          if (phase == 3'd7) begin
            if (words_left == 0)
              state <= IDLE;
            else begin
              word_addr  <= word_addr + 4;
              words_left <= words_left - 1'b1;
            end
          end
        end

        WRITE_ACK:
          state <= IDLE;

        default:
          state <= IDLE;
      endcase
    end
  end

endmodule

`default_nettype wire

`timescale 1ns / 1ps

// Von Neumann extractor: 01→0, 10→1, 00/11→discard.
// All 4 bit-pairs of the input byte evaluated in parallel.
// Priority-selects lowest-index valid pair per byte — one output bit max per cycle.
// For higher throughput see von_neumann_burst below.

module von_neumann_extractor (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       enable,
    input  wire [7:0] byte_in,
    input  wire       byte_valid,
    output reg        bit_out,
    output reg        bit_valid
);

wire [3:0] pair_ok  = { byte_in[7]^byte_in[6], byte_in[5]^byte_in[4],
                        byte_in[3]^byte_in[2], byte_in[1]^byte_in[0] };
wire [3:0] pair_val = { ~byte_in[6], ~byte_in[4], ~byte_in[2], ~byte_in[0] };

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        bit_out   <= 0;
        bit_valid <= 0;
    end else begin
        bit_valid <= 0;
        if (enable && byte_valid) begin
            casez (pair_ok)
                4'b1???: begin bit_out <= pair_val[3]; bit_valid <= 1; end
                4'b01??: begin bit_out <= pair_val[2]; bit_valid <= 1; end
                4'b001?: begin bit_out <= pair_val[1]; bit_valid <= 1; end
                4'b0001: begin bit_out <= pair_val[0]; bit_valid <= 1; end
                default: ; // all pairs matched — discard
            endcase
        end
    end
end

endmodule


// Burst variant — outputs ALL valid pairs from one byte.
// Feeds the Keccak absorb path faster during initial seeding.

module von_neumann_burst (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       enable,
    input  wire [7:0] byte_in,
    input  wire       byte_valid,
    output reg  [3:0] bits_out,
    output reg  [2:0] bits_count,
    output reg        burst_valid
);

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        bits_out    <= 0;
        bits_count  <= 0;
        burst_valid <= 0;
    end else begin
        burst_valid <= 0;
        if (enable && byte_valid) begin
            reg [3:0] tmp; reg [2:0] cnt; integer k;
            tmp = 0; cnt = 0;
            for (k = 0; k < 4; k = k + 1) begin
                if (byte_in[2*k] ^ byte_in[2*k+1]) begin
                    tmp[cnt] = ~byte_in[2*k];
                    cnt = cnt + 1;
                end
            end
            if (cnt) begin
                bits_out    <= tmp;
                bits_count  <= cnt;
                burst_valid <= 1;
            end
        end
    end
end

endmodule

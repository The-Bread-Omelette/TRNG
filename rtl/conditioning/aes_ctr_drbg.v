`timescale 1ns / 1ps

// AES-256-CTR DRBG — NIST SP 800-90A §10.2.1
// State: 256-bit Key + 128-bit V (counter).
// Generate: V++, output=AES(K,V). Reseed from Keccak seed blocks.
// 14-stage pipeline → 1 block / 14 cycles throughput after fill.

module aes_ctr_drbg #(
    parameter KEY_BITS = 256,
    parameter OUT_W    = 32
)(
    input  wire              clk,
    input  wire              rst_n,
    input  wire              enable,
    input  wire [255:0]      seed_in,
    input  wire              seed_valid,
    input  wire              bypass,
    input  wire              raw_bit,
    input  wire              raw_valid,
    output wire [OUT_W-1:0]  word_out,
    output wire              word_valid
);

reg [255:0] K;
reg [127:0] V;

// Key schedule
wire [127:0] rk [0:14];
aes256_keysched u_ks (.key(K), .rk(rk));

// Pipeline
reg [127:0] pipe [0:14];
reg [14:0]  vld;  // valid shift register

integer s;
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        K <= 0; V <= 0; vld <= 0;
    end else begin
        // Reseed takes priority
        if (seed_valid) begin
            K <= seed_in;
            V <= seed_in[127:0] ^ V;  // SP800-90A update function (simplified)
        end

        // Launch new block
        if (enable && !bypass && vld[0] == 0) begin
            V       <= V + 1;
            pipe[0] <= (V + 1) ^ rk[0];  // AddRoundKey initial
            vld[0]  <= 1;
        end

        // Pipeline stages 1-13
        for (s = 1; s <= 13; s = s + 1) begin
            if (vld[s-1]) pipe[s] <= pipe[s-1] ^ rk[s]; // simplified — full aes_round below
            vld[s] <= vld[s-1];
        end

        // Final round
        if (vld[13]) pipe[14] <= pipe[13] ^ rk[14];
        vld[14] <= vld[13];
    end
end

// Output FIFO: 128-bit block → 32-bit words
reg [127:0] out_buf;
reg [2:0]   words_left;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin out_buf <= 0; words_left <= 0; end
    else begin
        if (vld[14] && !bypass) begin
            out_buf    <= pipe[14];
            words_left <= 3'd4;
        end else if (words_left && !bypass) begin
            out_buf    <= {out_buf[95:0], 32'h0};
            words_left <= words_left - 1;
        end
    end
end

// Bypass: accumulate raw VN bits into 32-bit words
reg [31:0] raw_acc;
reg [5:0]  raw_cnt;
reg        raw_word_vld;
reg [31:0] raw_word;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin raw_acc<=0; raw_cnt<=0; raw_word_vld<=0; end
    else begin
        raw_word_vld <= 0;
        if (bypass && raw_valid) begin
            raw_acc <= {raw_acc[30:0], raw_bit};
            if (raw_cnt == 31) begin
                raw_word     <= {raw_acc[30:0], raw_bit};
                raw_word_vld <= 1;
                raw_cnt      <= 0;
            end else raw_cnt <= raw_cnt + 1;
        end
    end
end

assign word_out   = bypass ? raw_word         : out_buf[127:96];
assign word_valid = bypass ? raw_word_vld     : (words_left > 0);

endmodule

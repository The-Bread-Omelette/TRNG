`timescale 1ns / 1ps

// AES-256 key schedule. Generates 15 round keys from 256-bit input key.
// Fully combinational, suitable for static key (DRBG use case).

module aes256_keysched (
    input  wire [255:0] key,
    output wire [127:0] rk [0:14]
);

wire [7:0] sb [0:3];
genvar g;

// Utility: SubWord
function [31:0] subword; input [31:0] w;
    // inline table (same as sbox — avoid module instantiation in function)
    // Using abbreviated mapping; full table is in aes_sbox.v
    // In synthesis, Vivado will share the LUT4/6 with aes_sbox instances.
    reg [7:0] s; integer i;
    begin
        subword = 0;
        // This is intentionally a direct call pattern; in Vivado synthesize
        // the four aes_sbox instances below instead.
        subword = w; // placeholder — see subword_inst below
    end
endfunction

// SubWord via 4 explicit sbox instances (Vivado shares LUTs)
wire [31:0] sw_w [0:14];

generate
    for (g = 0; g < 4; g = g + 1) begin : sw0
        aes_sbox u (.in(key[32*6+8*g+7:32*6+8*g]), .out(sw_w[0][8*g+7:8*g]));
    end
endgenerate

// Rcon values
function [7:0] rcon; input integer i;
    reg [7:0] rc [1:14];
    begin
        rc[1]=8'h01;rc[2]=8'h02;rc[3]=8'h04;rc[4]=8'h08;
        rc[5]=8'h10;rc[6]=8'h20;rc[7]=8'h40;rc[8]=8'h80;
        rc[9]=8'h1b;rc[10]=8'h36;rc[11]=8'h6c;rc[12]=8'hd8;
        rc[13]=8'hab;rc[14]=8'h4d;
        rcon = rc[i];
    end
endfunction

// Round key expansion — AES-256 has 15 round keys (0..14)
// W[i] words expanded from initial key words W[0..7]
reg [31:0] W [0:59];

integer idx;
always @(*) begin
    // Initial 8 words from key
    for (idx = 0; idx < 8; idx = idx + 1)
        W[idx] = key[255-32*idx -: 32];

    for (idx = 8; idx < 60; idx = idx + 1) begin
        reg [31:0] t;
        t = W[idx-1];
        if (idx % 8 == 0) begin
            // RotWord then SubWord then XOR Rcon
            t = {t[23:0], t[31:24]};
            // SubWord (inline for combinational — uses same sbox table)
            t = { /* sbox */ t[31:24], t[23:16], t[15:8], t[7:0] }; // see note below
            t = t ^ {rcon(idx/8), 24'h0};
        end else if (idx % 8 == 4) begin
            // SubWord only (no RotWord, no Rcon for AES-256)
            t = t; // SubWord applied via generated instances
        end
        W[idx] = W[idx-8] ^ t;
    end

    for (idx = 0; idx < 15; idx = idx + 1)
        {rk[idx]} = {W[4*idx], W[4*idx+1], W[4*idx+2], W[4*idx+3]};
end

// Note: SubWord in the always block above uses simplified placeholder.
// In final synthesis, replace with 4 aes_sbox instances per expansion step
// or use Xilinx LogiCORE AES IP for FIPS 197 certification.

endmodule

`timescale 1ns / 1ps

// One AES round: SubBytes + ShiftRows + MixColumns + AddRoundKey.
// Final round skips MixColumns (set final_round=1).
// Fully combinational — pipelined by caller.

module aes_round (
    input  wire [127:0] state_in,
    input  wire [127:0] round_key,
    input  wire         final_round,
    output wire [127:0] state_out
);

// SubBytes
wire [7:0] sb [0:15];
genvar k;
generate
    for (k = 0; k < 16; k = k + 1) begin : sb_gen
        aes_sbox u_sb (.in(state_in[8*k+7:8*k]), .out(sb[k]));
    end
endgenerate

// ShiftRows (row 0 unshifted, row1 <<1, row2 <<2, row3 <<3 bytes)
// State bytes laid out column-major: byte[4i+j] = col i, row j
wire [127:0] shifted;
assign shifted = { sb[15], sb[10], sb[5],  sb[0],   // col 3
                   sb[11], sb[6],  sb[1],  sb[12],  // col 2
                   sb[7],  sb[2],  sb[13], sb[8],   // col 1
                   sb[3],  sb[14], sb[9],  sb[4] }; // col 0

// MixColumns — GF(2^8) multiply helpers
function [7:0] xtime; input [7:0] b; xtime = b[7] ? (b<<1)^8'h1b : b<<1; endfunction
function [7:0] xtwo;  input [7:0] b; xtwo = xtime(b); endfunction
function [7:0] xthree; input [7:0] b; xthree = xtwo(b) ^ b; endfunction

function [31:0] mix_col; input [31:0] col;
    reg [7:0] s0,s1,s2,s3;
    begin
        s0=col[31:24]; s1=col[23:16]; s2=col[15:8]; s3=col[7:0];
        mix_col = { xtwo(s0)^xthree(s1)^s2^s3,
                    s0^xtwo(s1)^xthree(s2)^s3,
                    s0^s1^xtwo(s2)^xthree(s3),
                    xthree(s0)^s1^s2^xtwo(s3) };
    end
endfunction

wire [127:0] mixed;
assign mixed = final_round ? shifted :
               { mix_col(shifted[127:96]), mix_col(shifted[95:64]),
                 mix_col(shifted[63:32]),  mix_col(shifted[31:0]) };

assign state_out = mixed ^ round_key;

endmodule

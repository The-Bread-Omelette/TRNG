`timescale 1ns / 1ps

// XOR-combines debiased bits from 3 sources.
// src_sel: 00=all XOR'd (production), 01/10/11=single source (debug).
// Holds latest bit per source; emits when all required sources have fresh data.

module entropy_combiner (
    input  wire       clk,
    input  wire       rst_n,
    input  wire [1:0] src_sel,
    input  wire       bit_chua,   input  wire valid_chua,
    input  wire       bit_zener,  input  wire valid_zener,
    input  wire       bit_rf,     input  wire valid_rf,
    output reg        bit_out,
    output reg        bit_valid
);

reg b0, b1, b2;
reg f0, f1, f2; // fresh flags

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        {b0,b1,b2} <= 3'b0;
        {f0,f1,f2} <= 3'b0;
        bit_valid  <= 0;
    end else begin
        bit_valid <= 0;

        if (valid_chua)  begin b0 <= bit_chua;  f0 <= 1; end
        if (valid_zener) begin b1 <= bit_zener; f1 <= 1; end
        if (valid_rf)    begin b2 <= bit_rf;    f2 <= 1; end

        case (src_sel)
            2'b00: if (f0 & f1 & f2) begin
                       bit_out <= b0 ^ b1 ^ b2;
                       bit_valid <= 1;
                       {f0,f1,f2} <= 3'b0;
                   end
            2'b01: if (f0) begin bit_out <= b0; bit_valid <= 1; f0 <= 0; end
            2'b10: if (f1) begin bit_out <= b1; bit_valid <= 1; f1 <= 0; end
            2'b11: if (f2) begin bit_out <= b2; bit_valid <= 1; f2 <= 0; end
        endcase
    end
end

endmodule

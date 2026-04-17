`timescale 1ns / 1ps

// 8N1 UART with 16-deep input FIFO. BAUD_DIV = f_clk / baud.

module uart_tx #(
    parameter BAUD_DIV = 868
)(
    input  wire       clk, rst_n,
    input  wire [7:0] data_in,
    input  wire       data_valid,
    output reg        tx
);

localparam BDW = $clog2(BAUD_DIV);

reg [7:0]  fifo [0:15];
reg [3:0]  wp, rp;
reg [4:0]  fcnt;
wire       ffull  = fcnt[4];
wire       fempty = (fcnt == 0);

reg [BDW-1:0] bdiv;
reg            btick;

always @(posedge clk) begin
    btick <= 0;
    if (bdiv == BAUD_DIV-1) begin bdiv <= 0; btick <= 1; end
    else bdiv <= bdiv + 1;
end

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin wp<=0; rp<=0; fcnt<=0; end
    else begin
        if (data_valid && !ffull) begin fifo[wp]<=data_in; wp<=wp+1; fcnt<=fcnt+1; end
        if (tx_pop)                begin rp<=rp+1; fcnt<=fcnt-1; end
    end
end

localparam IDLE=2'd0, START=2'd1, DATA=2'd2, STOP=2'd3;
reg [1:0]  tstate;
reg [7:0]  sr;
reg [3:0]  bcnt;
reg        tx_pop;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin tstate<=IDLE; tx<=1; tx_pop<=0; end
    else begin
        tx_pop <= 0;
        case (tstate)
            IDLE:  begin tx<=1; if (!fempty && btick) begin sr<=fifo[rp]; tx_pop<=1; tstate<=START; end end
            START: begin if (btick) begin tx<=0; bcnt<=0; tstate<=DATA; end end
            DATA:  begin if (btick) begin tx<=sr[0]; sr<={1'b1,sr[7:1]}; bcnt<=bcnt+1;
                             if (bcnt==7) tstate<=STOP; end end
            STOP:  begin if (btick) begin tx<=1; tstate<=IDLE; end end
        endcase
    end
end

endmodule

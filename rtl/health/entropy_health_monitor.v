`timescale 1ns / 1ps

// NIST SP800-90B §4.4 continuous health tests.
// RCT threshold C=41  (H=0.5, alpha=2^-20)
// APT window W=512, threshold B=410

module entropy_health_monitor (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       chua_active,
    input  wire       zener_active,
    input  wire       rf_active,
    input  wire       raw_bit_chua, input  wire valid_chua,
    input  wire       raw_bit_zen,  input  wire valid_zener,
    input  wire       raw_bit_rf,   input  wire valid_rf,
    output wire [2:0] health_ok,
    output wire       alarm,
    output wire [7:0] rct_fail,
    output wire [7:0] apt_fail
);

wire [2:0] live;
reg [2:0] live_s0, live_s1;
always @(posedge clk) {live_s1, live_s0} <= {live_s0, {rf_active, zener_active, chua_active}};

wire rct [0:2], apt [0:2];

health_test_unit #(.RCT_C(41), .APT_W(512), .APT_B(410)) u0
    (.clk(clk), .rst_n(rst_n), .bit_in(raw_bit_chua), .valid(valid_chua),
     .rct_fail(rct[0]), .apt_fail(apt[0]));

health_test_unit #(.RCT_C(41), .APT_W(512), .APT_B(410)) u1
    (.clk(clk), .rst_n(rst_n), .bit_in(raw_bit_zen),  .valid(valid_zener),
     .rct_fail(rct[1]), .apt_fail(apt[1]));

health_test_unit #(.RCT_C(41), .APT_W(512), .APT_B(410)) u2
    (.clk(clk), .rst_n(rst_n), .bit_in(raw_bit_rf),   .valid(valid_rf),
     .rct_fail(rct[2]), .apt_fail(apt[2]));

assign health_ok = { live_s1[2] & ~rct[2] & ~apt[2],
                     live_s1[1] & ~rct[1] & ~apt[1],
                     live_s1[0] & ~rct[0] & ~apt[0] };
assign alarm     = ~(&health_ok);
assign rct_fail  = {5'b0, rct[2], rct[1], rct[0]};
assign apt_fail  = {5'b0, apt[2], apt[1], apt[0]};

endmodule


module health_test_unit #(
    parameter RCT_C = 41,
    parameter APT_W = 512,
    parameter APT_B = 410
)(
    input  wire clk, rst_n,
    input  wire bit_in, valid,
    output reg  rct_fail, apt_fail
);

// Repetition Count Test
reg       prev;
reg [7:0] rep;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin prev<=0; rep<=1; rct_fail<=0; end
    else if (valid) begin
        if (bit_in == prev) begin
            rep <= rep + 1;
            if (rep >= RCT_C - 1) rct_fail <= 1;
        end else begin
            rep <= 1; rct_fail <= 0;
        end
        prev <= bit_in;
    end
end

// Adaptive Proportion Test
reg [9:0] wcnt, pcnt;
reg       init_bit, inited;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin wcnt<=0; pcnt<=0; inited<=0; apt_fail<=0; end
    else if (valid) begin
        if (!inited) begin
            init_bit <= bit_in; inited <= 1; wcnt <= 1; pcnt <= 0;
        end else begin
            wcnt <= wcnt + 1;
            if (bit_in == init_bit) pcnt <= pcnt + 1;
            if (wcnt == APT_W - 1) begin
                apt_fail <= (pcnt > APT_B);
                wcnt <= 0; pcnt <= 0; inited <= 0;
            end
        end
    end
end

endmodule

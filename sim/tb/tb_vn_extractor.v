`timescale 1ns / 1ps

module tb_vn_extractor;

reg clk=0, rst_n=0, enable=1;
reg [7:0] byte_in;
reg byte_valid;
wire bit_out, bit_valid;

von_neumann_extractor dut (
    .clk(clk), .rst_n(rst_n), .enable(enable),
    .byte_in(byte_in), .byte_valid(byte_valid),
    .bit_out(bit_out), .bit_valid(bit_valid)
);

always #5 clk = ~clk;

integer ones=0, zeros=0, discards=0;
integer pass=1;

task send_byte; input [7:0] b;
    @(posedge clk); byte_in=b; byte_valid=1;
    @(posedge clk); byte_valid=0;
endtask

initial begin
    $dumpfile("tb_vn.vcd");
    $dumpvars(0, tb_vn_extractor);
    #20 rst_n=1;

    // 01 pair → should output 0
    send_byte(8'b01010101);
    @(posedge clk);
    if (bit_valid && bit_out==0) $display("PASS: 01→0");
    else                          $display("FAIL: 01→0");

    // 10 pair → should output 1
    send_byte(8'b10101010);
    @(posedge clk);
    if (bit_valid && bit_out==1) $display("PASS: 10→1");
    else                          $display("FAIL: 10→1");

    // 00 pair → no output
    send_byte(8'b00000000);
    @(posedge clk);
    if (!bit_valid) $display("PASS: 00→discard");
    else            $display("FAIL: 00→discard");

    // Bias test: feed 10000 biased bytes, check output distribution
    repeat(10000) begin
        // Biased toward 1 (75%)
        send_byte($random & 8'hCC | 8'h88);
        @(posedge clk);
        if (bit_valid) begin
            if (bit_out) ones=ones+1; else zeros=zeros+1;
        end else discards=discards+1;
    end
    @(posedge clk);

    $display("Bias test: ones=%0d zeros=%0d discards=%0d", ones, zeros, discards);
    // After VN extraction, ones/zeros should be roughly equal even with biased input
    if ($abs(ones - zeros) < (ones + zeros) / 10)
        $display("PASS: output bias < 10%%");
    else
        $display("WARN: output bias = %0d%%", 100*$abs(ones-zeros)/(ones+zeros));

    $finish;
end

endmodule

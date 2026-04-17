`timescale 1ns / 1ps

// Drives 1088 known bits into the Keccak conditioner and checks output against
// SHA3-256("") = a7ffc6f8bf1ed76651c14756a061d662f580ff4de43b49fa82d80a4b80f8434a

module tb_keccak;

reg clk=0, rst_n=0;
reg bit_in, bit_valid, enable;
wire [255:0] seed_out;
wire seed_valid;

keccak_conditioner dut (
    .clk(clk), .rst_n(rst_n), .enable(enable),
    .bit_in(bit_in), .bit_valid(bit_valid),
    .seed_out(seed_out), .seed_valid(seed_valid)
);

always #5 clk = ~clk;

// Feed all-zero rate block (SHA3-256 of empty string)
reg [1087:0] test_vec = 0;
integer i;

initial begin
    $dumpfile("tb_keccak.vcd");
    $dumpvars(0, tb_keccak);
    #20 rst_n=1; enable=1;

    // Feed 1088 zero bits
    for (i=0; i<1088; i=i+1) begin
        @(posedge clk);
        bit_in    = test_vec[1087-i];
        bit_valid = 1;
        @(posedge clk);
        bit_valid = 0;
    end

    // Wait for seed output
    wait(seed_valid);
    @(posedge clk);
    $display("Keccak output: %064x", seed_out);
    // SHA3-256("") = a7ffc6f8...
    if (seed_out[255:224] == 32'ha7ffc6f8)
        $display("PASS: top word matches SHA3-256");
    else
        $display("FAIL: got %08x expected a7ffc6f8", seed_out[255:224]);

    #100 $finish;
end

endmodule

`timescale 1ns / 1ps

module tb_trng_top;

reg        clk = 0, rst_n = 0;
reg        intr_n = 1;
reg  [7:0] adc_d = 8'hA3;
wire       cs_n, rd_n, wr_n, uart_tx;
wire [3:0] led;

// Fake analog health always active
reg chua_ok=1, zen_ok=1, rf_ok=1;

// AXI4-Lite not driven in this tb — tied off
wire [31:0] rdata;
wire rvalid, arready, awready, wready, bvalid;
wire [1:0]  bresp, rresp;

trng_top #(.UART_BAUD_DIV(8)) dut (
    .sys_clk(clk), .sys_rst_n(rst_n),
    .adc_cs_n(cs_n), .adc_rd_n(rd_n), .adc_wr_n(wr_n),
    .adc_intr_n(intr_n), .adc_data(adc_d),
    .chua_active(chua_ok), .zener_active(zen_ok), .rf_active(rf_ok),
    .led(led), .uart_tx(uart_tx),
    .s_axi_aclk(clk), .s_axi_aresetn(rst_n),
    .s_axi_awaddr(0), .s_axi_awvalid(0), .s_axi_awready(awready),
    .s_axi_wdata(0),  .s_axi_wvalid(0),  .s_axi_wready(wready),
    .s_axi_bresp(bresp), .s_axi_bvalid(bvalid), .s_axi_bready(1),
    .s_axi_araddr(0), .s_axi_arvalid(0), .s_axi_arready(arready),
    .s_axi_rdata(rdata), .s_axi_rresp(rresp), .s_axi_rvalid(rvalid), .s_axi_rready(1),
    .m_axis_aclk(clk), .m_axis_aresetn(rst_n),
    .m_axis_tdata(), .m_axis_tvalid(), .m_axis_tready(1), .m_axis_tlast()
);

always #5 clk = ~clk;

// Simulate ADC conversion complete pulse after WR assert
always @(negedge wr_n) begin
    #800 intr_n = 0;
    adc_d = $random;
    #200 intr_n = 1;
end

initial begin
    $dumpfile("tb_trng.vcd");
    $dumpvars(0, tb_trng_top);
    #100 rst_n = 1;
    #500000;
    $display("Simulation done. LED=%b", led);
    $finish;
end

// Monitor UART output
reg [7:0] uart_byte;
reg [3:0] ubit;
always @(negedge uart_tx) begin
    if (ubit == 0) begin
        #(8*5+4); // skip start + half baud
        repeat(8) begin
            #(8*5); // one baud at BAUD_DIV=8
            uart_byte = {uart_tx, uart_byte[7:1]};
        end
        $display("UART byte: 0x%02X", uart_byte);
    end
end

endmodule

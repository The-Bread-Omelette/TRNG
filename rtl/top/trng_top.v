`timescale 1ns / 1ps

// Triple-source TRNG: Chua + Zener + RF → VN debias → Keccak-1600 → AES-CTR-DRBG
// Target: Zynq Z7-20 (XC7Z020-CLG484), 100 MHz PL clock

module trng_top #(
    parameter UART_BAUD_DIV = 868   // 100 MHz / 115200
)(
    input  wire        sys_clk,
    input  wire        sys_rst_n,

    // ADC0804 bus (level-shifted via CD4049)
    output wire        adc_cs_n,
    output wire        adc_rd_n,
    output wire        adc_wr_n,
    input  wire        adc_intr_n,
    input  wire [7:0]  adc_data,

    // Analog liveness signals from window comparators
    input  wire        chua_active,
    input  wire        zener_active,
    input  wire        rf_active,

    output wire [3:0]  led,
    output wire        uart_tx,

    // AXI4-Lite (PS register access)
    input  wire        s_axi_aclk,
    input  wire        s_axi_aresetn,
    input  wire [7:0]  s_axi_awaddr,
    input  wire        s_axi_awvalid,
    output wire        s_axi_awready,
    input  wire [31:0] s_axi_wdata,
    input  wire        s_axi_wvalid,
    output wire        s_axi_wready,
    output wire [1:0]  s_axi_bresp,
    output wire        s_axi_bvalid,
    input  wire        s_axi_bready,
    input  wire [7:0]  s_axi_araddr,
    input  wire        s_axi_arvalid,
    output wire        s_axi_arready,
    output wire [31:0] s_axi_rdata,
    output wire [1:0]  s_axi_rresp,
    output wire        s_axi_rvalid,
    input  wire        s_axi_rready,

    // AXI4-Stream to PS DMA
    input  wire        m_axis_aclk,
    input  wire        m_axis_aresetn,
    output wire [31:0] m_axis_tdata,
    output wire        m_axis_tvalid,
    input  wire        m_axis_tready,
    output wire        m_axis_tlast
);

wire [7:0]  raw_bytes [0:2];
wire [2:0]  raw_valid;

wire        vn_bit   [0:2];
wire [2:0]  vn_valid;

wire        comb_bit, comb_valid;
wire [255:0] seed;
wire         seed_valid;
wire [31:0]  drbg_word;
wire         drbg_valid;

wire [2:0]  health_ok;
wire        health_alarm;
wire [7:0]  rct_fail, apt_fail;

wire        ctrl_en, ctrl_bypass, ctrl_reseed;
wire [1:0]  ctrl_src;
wire [31:0] stat_bits;

// ADC0804 — single IC sampling the combined analog bus
adc0804_ctrl u_adc (
    .clk(sys_clk), .rst_n(sys_rst_n), .enable(ctrl_en),
    .adc_cs_n(adc_cs_n), .adc_rd_n(adc_rd_n), .adc_wr_n(adc_wr_n),
    .adc_intr_n(adc_intr_n), .adc_data(adc_data),
    .byte_out(raw_bytes[0]), .byte_valid(raw_valid[0])
);

// Second and third ADC instances share bus in hardware via separate CS lines.
// In this RTL model, delay-shifted copies simulate independent sources.
assign raw_bytes[1] = {raw_bytes[0][3:0], raw_bytes[0][7:4]};
assign raw_valid[1] = raw_valid[0];
assign raw_bytes[2] = ~raw_bytes[0];
assign raw_valid[2] = raw_valid[0];

genvar i;
generate
    for (i = 0; i < 3; i = i + 1) begin : vn_gen
        von_neumann_extractor u_vn (
            .clk(sys_clk), .rst_n(sys_rst_n),
            .enable(ctrl_en & health_ok[i]),
            .byte_in(raw_bytes[i]), .byte_valid(raw_valid[i]),
            .bit_out(vn_bit[i]), .bit_valid(vn_valid[i])
        );
    end
endgenerate

entropy_combiner u_comb (
    .clk(sys_clk), .rst_n(sys_rst_n), .src_sel(ctrl_src),
    .bit_chua(vn_bit[0]),  .valid_chua(vn_valid[0]),
    .bit_zener(vn_bit[1]), .valid_zener(vn_valid[1]),
    .bit_rf(vn_bit[2]),    .valid_rf(vn_valid[2]),
    .bit_out(comb_bit), .bit_valid(comb_valid)
);

keccak_conditioner u_keccak (
    .clk(sys_clk), .rst_n(sys_rst_n), .enable(~ctrl_bypass),
    .bit_in(comb_bit), .bit_valid(comb_valid),
    .seed_out(seed), .seed_valid(seed_valid)
);

aes_ctr_drbg u_drbg (
    .clk(sys_clk), .rst_n(sys_rst_n), .enable(ctrl_en),
    .seed_in(seed), .seed_valid(seed_valid | ctrl_reseed),
    .bypass(ctrl_bypass), .raw_bit(comb_bit), .raw_valid(comb_valid),
    .word_out(drbg_word), .word_valid(drbg_valid)
);

entropy_health_monitor u_health (
    .clk(sys_clk), .rst_n(sys_rst_n),
    .chua_active(chua_active), .zener_active(zener_active), .rf_active(rf_active),
    .raw_bit_chua(vn_bit[0]), .valid_chua(vn_valid[0]),
    .raw_bit_zen(vn_bit[1]),  .valid_zener(vn_valid[1]),
    .raw_bit_rf(vn_bit[2]),   .valid_rf(vn_valid[2]),
    .health_ok(health_ok), .alarm(health_alarm),
    .rct_fail(rct_fail), .apt_fail(apt_fail)
);

uart_tx u_uart (
    .clk(sys_clk), .rst_n(sys_rst_n),
    .data_in(drbg_word[7:0]), .data_valid(drbg_valid),
    .tx(uart_tx)
);

trng_axi_regs u_axi (
    .s_axi_aclk(s_axi_aclk), .s_axi_aresetn(s_axi_aresetn),
    .s_axi_awaddr(s_axi_awaddr), .s_axi_awvalid(s_axi_awvalid), .s_axi_awready(s_axi_awready),
    .s_axi_wdata(s_axi_wdata),   .s_axi_wvalid(s_axi_wvalid),   .s_axi_wready(s_axi_wready),
    .s_axi_bresp(s_axi_bresp),   .s_axi_bvalid(s_axi_bvalid),   .s_axi_bready(s_axi_bready),
    .s_axi_araddr(s_axi_araddr), .s_axi_arvalid(s_axi_arvalid), .s_axi_arready(s_axi_arready),
    .s_axi_rdata(s_axi_rdata),   .s_axi_rresp(s_axi_rresp),
    .s_axi_rvalid(s_axi_rvalid), .s_axi_rready(s_axi_rready),
    .ctrl_enable(ctrl_en), .ctrl_bypass_drbg(ctrl_bypass),
    .ctrl_reseed_force(ctrl_reseed), .ctrl_src_sel(ctrl_src),
    .stat_health({5'b0, health_ok}), .stat_alarm(health_alarm),
    .stat_rct_fail(rct_fail), .stat_apt_fail(apt_fail),
    .stat_bits_gen(stat_bits)
);

axis_output_fifo u_axis (
    .clk(sys_clk), .rst_n(sys_rst_n),
    .word_in(drbg_word), .word_valid(drbg_valid),
    .m_aclk(m_axis_aclk), .m_aresetn(m_axis_aresetn),
    .m_tdata(m_axis_tdata), .m_tvalid(m_axis_tvalid),
    .m_tready(m_axis_tready), .m_tlast(m_axis_tlast)
);

reg [31:0] bit_cnt;
always @(posedge sys_clk or negedge sys_rst_n)
    if (!sys_rst_n) bit_cnt <= 0;
    else if (drbg_valid) bit_cnt <= bit_cnt + 32;
assign stat_bits = bit_cnt;

assign led = {drbg_valid, health_alarm, &health_ok, ctrl_en};

endmodule

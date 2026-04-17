`timescale 1ns / 1ps

// 256×32 async FIFO (gray-code pointer CDC) between TRNG PL and PS DMA domains.
// TLAST every 16 words (64-byte DMA burst alignment).

module axis_output_fifo #(
    parameter DEPTH = 256,
    parameter DW    = 32
)(
    input  wire        clk, rst_n,
    input  wire [DW-1:0] word_in,
    input  wire        word_valid,
    input  wire        m_aclk, m_aresetn,
    output wire [DW-1:0] m_tdata,
    output wire        m_tvalid, m_tlast,
    input  wire        m_tready
);

localparam AW = 8; // log2(DEPTH)

reg [DW-1:0] mem [0:DEPTH-1];

reg [AW:0] wptr, rptr;
wire [AW:0] wptr_g = wptr ^ (wptr >> 1);
wire [AW:0] rptr_g = rptr ^ (rptr >> 1);

reg [AW:0] wptr_g_s0, wptr_g_s1; // wptr synced to read domain
reg [AW:0] rptr_g_s0, rptr_g_s1; // rptr synced to write domain

always @(posedge m_aclk or negedge m_aresetn)
    if (!m_aresetn) {wptr_g_s1, wptr_g_s0} <= 0;
    else            {wptr_g_s1, wptr_g_s0} <= {wptr_g_s0, wptr_g};

always @(posedge clk or negedge rst_n)
    if (!rst_n) {rptr_g_s1, rptr_g_s0} <= 0;
    else        {rptr_g_s1, rptr_g_s0} <= {rptr_g_s0, rptr_g};

// Gray → binary
reg [AW:0] wptr_b_rd, rptr_b_wr;
integer i;
always @(*) begin
    wptr_b_rd[AW] = wptr_g_s1[AW];
    for (i = AW-1; i >= 0; i = i-1) wptr_b_rd[i] = wptr_b_rd[i+1] ^ wptr_g_s1[i];
    rptr_b_wr[AW] = rptr_g_s1[AW];
    for (i = AW-1; i >= 0; i = i-1) rptr_b_wr[i] = rptr_b_wr[i+1] ^ rptr_g_s1[i];
end

wire full  = (wptr[AW] != rptr_b_wr[AW]) && (wptr[AW-1:0] == rptr_b_wr[AW-1:0]);
wire empty = (wptr_b_rd == rptr);

// Write side
always @(posedge clk or negedge rst_n)
    if (!rst_n) wptr <= 0;
    else if (word_valid && !full) begin
        mem[wptr[AW-1:0]] <= word_in;
        wptr <= wptr + 1;
    end

// Read side
reg [3:0] burst_cnt;
always @(posedge m_aclk or negedge m_aresetn)
    if (!m_aresetn) begin rptr <= 0; burst_cnt <= 0; end
    else if (!empty && m_tready) begin
        rptr <= rptr + 1;
        burst_cnt <= burst_cnt + 1;
    end

assign m_tdata  = mem[rptr[AW-1:0]];
assign m_tvalid = !empty;
assign m_tlast  = (burst_cnt == 4'd15) && !empty && m_tready;

endmodule

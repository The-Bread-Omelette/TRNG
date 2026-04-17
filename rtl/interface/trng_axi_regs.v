`timescale 1ns / 1ps

// Register map (32-bit word-addressed):
//  0x00 CTRL   [0]=enable [1]=bypass_drbg [2]=reseed_force (self-clears) [4:3]=src_sel
//  0x04 STATUS [2:0]=health_ok [3]=alarm [11:4]=rct_fail [19:12]=apt_fail
//  0x08 BITS_LO bits generated [31:0]
//  0x0C VERSION 0x0001_0001

module trng_axi_regs (
    input  wire        s_axi_aclk,
    input  wire        s_axi_aresetn,
    input  wire [7:0]  s_axi_awaddr,  input  wire        s_axi_awvalid, output reg  s_axi_awready,
    input  wire [31:0] s_axi_wdata,   input  wire        s_axi_wvalid,  output reg  s_axi_wready,
    output reg  [1:0]  s_axi_bresp,   output reg         s_axi_bvalid,  input  wire s_axi_bready,
    input  wire [7:0]  s_axi_araddr,  input  wire        s_axi_arvalid, output reg  s_axi_arready,
    output reg  [31:0] s_axi_rdata,   output reg  [1:0]  s_axi_rresp,
    output reg         s_axi_rvalid,  input  wire        s_axi_rready,
    output reg         ctrl_enable,
    output reg         ctrl_bypass_drbg,
    output reg         ctrl_reseed_force,
    output reg  [1:0]  ctrl_src_sel,
    input  wire [7:0]  stat_health,
    input  wire        stat_alarm,
    input  wire [7:0]  stat_rct_fail,
    input  wire [7:0]  stat_apt_fail,
    input  wire [31:0] stat_bits_gen
);

reg [7:0] aw_lat;
reg [31:0] w_lat;

always @(posedge s_axi_aclk) begin
    if (!s_axi_aresetn) begin
        s_axi_awready <= 0; s_axi_wready <= 0;
        s_axi_bvalid  <= 0; s_axi_bresp  <= 0;
        ctrl_enable <= 1; ctrl_bypass_drbg <= 0;
        ctrl_reseed_force <= 0; ctrl_src_sel <= 0;
    end else begin
        ctrl_reseed_force <= 0;

        if (s_axi_awvalid && !s_axi_awready) begin
            s_axi_awready <= 1; aw_lat <= s_axi_awaddr;
        end else s_axi_awready <= 0;

        if (s_axi_wvalid && !s_axi_wready) begin
            s_axi_wready <= 1; w_lat <= s_axi_wdata;
        end else s_axi_wready <= 0;

        if (s_axi_awready && s_axi_wready) begin
            s_axi_bvalid <= 1; s_axi_bresp <= 0;
            if (aw_lat[5:2] == 4'h0) begin
                ctrl_enable       <= w_lat[0];
                ctrl_bypass_drbg  <= w_lat[1];
                ctrl_reseed_force <= w_lat[2];
                ctrl_src_sel      <= w_lat[4:3];
            end
        end
        if (s_axi_bvalid && s_axi_bready) s_axi_bvalid <= 0;
    end
end

always @(posedge s_axi_aclk) begin
    if (!s_axi_aresetn) begin
        s_axi_arready <= 0; s_axi_rvalid <= 0;
    end else begin
        if (s_axi_arvalid && !s_axi_arready) begin
            s_axi_arready <= 1; s_axi_rvalid <= 1; s_axi_rresp <= 0;
            case (s_axi_araddr[5:2])
                4'h0: s_axi_rdata <= {27'b0, ctrl_src_sel, ctrl_reseed_force,
                                       ctrl_bypass_drbg, ctrl_enable};
                4'h1: s_axi_rdata <= {12'b0, stat_apt_fail, stat_rct_fail,
                                       stat_alarm, stat_health[2:0]};
                4'h2: s_axi_rdata <= stat_bits_gen;
                4'h3: s_axi_rdata <= 32'h0001_0001;
                default: s_axi_rdata <= 32'hDEAD_BEEF;
            endcase
        end else s_axi_arready <= 0;
        if (s_axi_rvalid && s_axi_rready) s_axi_rvalid <= 0;
    end
end

endmodule

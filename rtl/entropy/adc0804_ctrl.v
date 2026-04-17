`timescale 1ns / 1ps

// ADC0804 sequencer. WR pulse starts conversion, polls INTR_N, latches on RD.
// Timing from TI SLAS557: WR min 100ns, conv ~73us @ 640kHz RC, RD min 135ns.
// At 100MHz: 20 cycles = 200ns for both pulses (safe margin).

module adc0804_ctrl (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       enable,
    output reg        adc_cs_n,
    output reg        adc_rd_n,
    output reg        adc_wr_n,
    input  wire       adc_intr_n,
    input  wire [7:0] adc_data,
    output reg  [7:0] byte_out,
    output reg        byte_valid
);

localparam [2:0]
    IDLE      = 3'd0,
    WR_PULSE  = 3'd1,
    WAIT_CONV = 3'd2,
    RD_PULSE  = 3'd3,
    LATCH     = 3'd4;

localparam PULSE_W   = 5'd20;
localparam IDLE_GAP  = 10'd100;   // ~1us between conversions
localparam TIMEOUT   = 14'd10000; // 100us watchdog

reg [2:0]  state;
reg [4:0]  pcnt;
reg [9:0]  idle_cnt;
reg [13:0] timeout_cnt;

// 2FF sync on INTR_N
reg intr_s0, intr_s1;
always @(posedge clk) { intr_s1, intr_s0 } <= { intr_s0, adc_intr_n };

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        state       <= IDLE;
        adc_cs_n    <= 1;
        adc_rd_n    <= 1;
        adc_wr_n    <= 1;
        byte_valid  <= 0;
        idle_cnt    <= IDLE_GAP;
        pcnt        <= 0;
        timeout_cnt <= 0;
    end else begin
        byte_valid <= 0;
        if (idle_cnt) idle_cnt <= idle_cnt - 1;

        case (state)
            IDLE: begin
                adc_cs_n <= 1; adc_rd_n <= 1; adc_wr_n <= 1;
                if (enable && !idle_cnt) begin
                    adc_cs_n <= 0; adc_wr_n <= 0;
                    pcnt  <= 0;
                    state <= WR_PULSE;
                end
            end

            WR_PULSE: begin
                if (pcnt == PULSE_W - 1) begin
                    adc_wr_n    <= 1;
                    timeout_cnt <= 0;
                    state       <= WAIT_CONV;
                end else pcnt <= pcnt + 1;
            end

            WAIT_CONV: begin
                if (!intr_s1) begin
                    adc_rd_n <= 0;
                    pcnt     <= 0;
                    state    <= RD_PULSE;
                end else if (timeout_cnt == TIMEOUT) begin
                    adc_cs_n <= 1;
                    state    <= IDLE;
                end else timeout_cnt <= timeout_cnt + 1;
            end

            RD_PULSE: begin
                if (pcnt == PULSE_W - 1) state <= LATCH;
                else pcnt <= pcnt + 1;
            end

            LATCH: begin
                byte_out  <= adc_data;
                byte_valid <= 1;
                adc_rd_n  <= 1; adc_cs_n <= 1;
                idle_cnt  <= IDLE_GAP;
                state     <= IDLE;
            end
        endcase
    end
end

endmodule

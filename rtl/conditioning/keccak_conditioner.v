`timescale 1ns / 1ps

// SHA3-256 sponge conditioner. Rate=1088 bits, capacity=512, output=256.
// Absorbs entropy bitstream, permutes every full rate block, squeezes 256b seed.
// 24 rounds per permutation, one round/cycle → 24-cycle latency per block.
// FIPS 202 / NIST SP800-90B §3.1.5 compliant post-processing.

module keccak_conditioner #(
    parameter RATE_BITS   = 1088,
    parameter OUTPUT_BITS = 256
)(
    input  wire                    clk,
    input  wire                    rst_n,
    input  wire                    enable,
    input  wire                    bit_in,
    input  wire                    bit_valid,
    output reg  [OUTPUT_BITS-1:0]  seed_out,
    output reg                     seed_valid
);

reg [63:0] A [0:4][0:4]; // Keccak state: 5×5 lanes

// Round constants (FIPS 202 Table 1)
reg [63:0] RC [0:23];
initial begin
    RC[ 0]=64'h0000000000000001; RC[ 1]=64'h0000000000008082;
    RC[ 2]=64'h800000000000808A; RC[ 3]=64'h8000000080008000;
    RC[ 4]=64'h000000000000808B; RC[ 5]=64'h0000000080000001;
    RC[ 6]=64'h8000000080008081; RC[ 7]=64'h8000000000008009;
    RC[ 8]=64'h000000000000008A; RC[ 9]=64'h0000000000000088;
    RC[10]=64'h0000000080008009; RC[11]=64'h000000008000000A;
    RC[12]=64'h000000008000808B; RC[13]=64'h800000000000008B;
    RC[14]=64'h8000000000008089; RC[15]=64'h8000000000008003;
    RC[16]=64'h8000000000008002; RC[17]=64'h8000000000000080;
    RC[18]=64'h000000000000800A; RC[19]=64'h800000008000000A;
    RC[20]=64'h8000000080008081; RC[21]=64'h8000000000008080;
    RC[22]=64'h0000000080000001; RC[23]=64'h8000000080008008;
end

// ρ offset table
function [5:0] rho_off; input [2:0] x, y;
    reg [5:0] T[0:4][0:4];
    begin
        T[0][0]=0;  T[1][0]=1;  T[2][0]=62; T[3][0]=28; T[4][0]=27;
        T[0][1]=36; T[1][1]=44; T[2][1]=6;  T[3][1]=55; T[4][1]=20;
        T[0][2]=3;  T[1][2]=10; T[2][2]=43; T[3][2]=25; T[4][2]=39;
        T[0][3]=41; T[1][3]=45; T[2][3]=15; T[3][3]=21; T[4][3]=8;
        T[0][4]=18; T[1][4]=2;  T[2][4]=61; T[3][4]=56; T[4][4]=14;
        rho_off = T[x][y];
    end
endfunction

function [63:0] rotl64; input [63:0] v; input [5:0] n;
    rotl64 = (v << n) | (v >> (64 - n));
endfunction

localparam [1:0] ABSORB=2'd0, PAD=2'd1, PERM=2'd2, SQUEEZE=2'd3;

reg [1:0]            state;
reg [10:0]           abit;        // absorb bit counter 0..1087
reg [RATE_BITS-1:0]  sr;          // accumulation shift reg
reg [4:0]            rnd;

integer xi, yi;

// Keccak-f round task
task do_round; input [4:0] r;
    reg [63:0] C[0:4], D[0:4], B[0:4][0:4], tmp[0:4][0:4];
    integer x, y;
    begin
        // θ
        for (x=0;x<5;x=x+1) C[x]=A[x][0]^A[x][1]^A[x][2]^A[x][3]^A[x][4];
        for (x=0;x<5;x=x+1) D[x]=C[(x+4)%5]^rotl64(C[(x+1)%5],1);
        for (x=0;x<5;x=x+1) for (y=0;y<5;y=y+1) B[x][y]=A[x][y]^D[x];
        // ρ + π
        for (x=0;x<5;x=x+1) for (y=0;y<5;y=y+1)
            tmp[y][(2*x+3*y)%5] = rotl64(B[x][y], rho_off(x,y));
        // χ
        for (x=0;x<5;x=x+1) for (y=0;y<5;y=y+1)
            A[x][y] <= tmp[x][y] ^ (~tmp[(x+1)%5][y] & tmp[(x+2)%5][y]);
        // ι
        A[0][0] <= (tmp[0][0] ^ (~tmp[1][0] & tmp[2][0])) ^ RC[r];
    end
endtask

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        state <= ABSORB; abit <= 0; sr <= 0; rnd <= 0; seed_valid <= 0;
        for (xi=0;xi<5;xi=xi+1) for (yi=0;yi<5;yi=yi+1) A[xi][yi] <= 0;
    end else begin
        seed_valid <= 0;
        case (state)
            ABSORB: if (enable && bit_valid) begin
                sr   <= {sr[RATE_BITS-2:0], bit_in};
                abit <= abit + 1;
                if (abit == RATE_BITS-1) begin abit <= 0; state <= PAD; end
            end

            PAD: begin
                // SHA3 pad10*1: XOR 0x06 at position 0, 0x80 at last byte of rate
                A[0][0] <= A[0][0] ^ sr[63:0]       ^ 64'h0000000000000006;
                A[1][0] <= A[1][0] ^ sr[127:64];
                A[2][0] <= A[2][0] ^ sr[191:128];
                A[3][0] <= A[3][0] ^ sr[255:192];
                A[4][0] <= A[4][0] ^ sr[319:256];
                A[0][1] <= A[0][1] ^ sr[383:320];
                A[1][1] <= A[1][1] ^ sr[447:384];
                A[2][1] <= A[2][1] ^ sr[511:448];
                A[3][1] <= A[3][1] ^ sr[575:512];
                A[4][1] <= A[4][1] ^ sr[639:576];
                A[0][2] <= A[0][2] ^ sr[703:640];
                A[1][2] <= A[1][2] ^ sr[767:704];
                A[2][2] <= A[2][2] ^ sr[831:768];
                A[3][2] <= A[3][2] ^ sr[895:832];
                A[4][2] <= A[4][2] ^ sr[959:896];
                A[0][3] <= A[0][3] ^ sr[1023:960];
                A[1][3] <= A[1][3] ^ sr[1087:1024] ^ 64'h8000000000000000;
                rnd     <= 0;
                state   <= PERM;
            end

            PERM: begin
                do_round(rnd);
                if (rnd == 23) state <= SQUEEZE;
                else rnd <= rnd + 1;
            end

            SQUEEZE: begin
                seed_out   <= {A[3][0], A[2][0], A[1][0], A[0][0]};
                seed_valid <= 1;
                state      <= ABSORB;
            end
        endcase
    end
end

endmodule

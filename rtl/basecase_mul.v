// basecase_mul.v  -  multiply one pair of the NTT domain (FIPS 203 Alg. 12), all mod 3329
//     c0 = a0*b0 + a1*b1*gamma       c1 = a0*b1 + a1*b0
// All inputs must be smaller than 3329. One pair per clock; the answer comes 6 clocks later.
//
// "x mod 3329" without dividing:  q = (x * 5039) >> 24;  r = x - q*3329;  if (r >= 3329) r = r - 3329
// (checked in Python for every x up to 2*3328*3328: r is always below 2*3329)
module basecase_mul (
    input  wire        clk,
    input  wire [11:0] a0,
    input  wire [11:0] a1,
    input  wire [11:0] b0,
    input  wire [11:0] b1,
    input  wire [11:0] gamma,
    output reg  [11:0] c0,
    output reg  [11:0] c1
);
    localparam [12:0] M = 13'd5039;

    // ---- stage 1: the plain multiplications ----
    reg [23:0] m1, p00_1;
    reg [24:0] s1_1;
    reg [11:0] a1_1;
    always @(posedge clk) begin
        m1    <= b1 * gamma;
        p00_1 <= a0 * b0;
        s1_1  <= a0 * b1 + a1 * b0;
        a1_1  <= a1;
    end

    // ---- stage 2: quotient guess for t = (b1*gamma) mod 3329 ----
    wire [36:0] prt = m1 * M;
    reg  [12:0] qt_2;
    reg  [23:0] m2, p00_2;
    reg  [24:0] s1_2;
    reg  [11:0] a1_2;
    always @(posedge clk) begin
        qt_2  <= prt[36:24];
        m2    <= m1;
        p00_2 <= p00_1;
        s1_2  <= s1_1;
        a1_2  <= a1_1;
    end

    // ---- stage 3: t = m2 - q*3329, fixed once ----
    wire [24:0] qq3 = qt_2 * 12'd3329;
    wire [24:0] r3  = {1'b0, m2} - qq3;
    wire [24:0] f3  = (r3 >= 25'd3329) ? (r3 - 25'd3329) : r3;
    reg  [11:0] t_3;
    reg  [23:0] p00_3;
    reg  [24:0] s1_3;
    reg  [11:0] a1_3;
    always @(posedge clk) begin
        t_3   <= f3[11:0];
        p00_3 <= p00_2;
        s1_3  <= s1_2;
        a1_3  <= a1_2;
    end

    // ---- stage 4: c0 before reduction ----
    reg [24:0] c0x_4, s1_4;
    always @(posedge clk) begin
        c0x_4 <= p00_3 + a1_3 * t_3;
        s1_4  <= s1_3;
    end

    // ---- stage 5: quotient guesses for c0 and c1 ----
    wire [37:0] pr0 = c0x_4 * M;
    wire [37:0] pr1 = s1_4  * M;
    reg  [12:0] q0_5, q1_5;
    reg  [24:0] c0x_5, s1_5;
    always @(posedge clk) begin
        q0_5  <= pr0[36:24];
        q1_5  <= pr1[36:24];
        c0x_5 <= c0x_4;
        s1_5  <= s1_4;
    end

    // ---- stage 6: final answers ----
    wire [24:0] e0 = c0x_5 - q0_5 * 12'd3329;
    wire [24:0] e1 = s1_5  - q1_5 * 12'd3329;
    wire [24:0] g0 = (e0 >= 25'd3329) ? (e0 - 25'd3329) : e0;
    wire [24:0] g1 = (e1 >= 25'd3329) ? (e1 - 25'd3329) : e1;
    always @(posedge clk) begin
        c0 <= g0[11:0];
        c1 <= g1[11:0];
    end
endmodule
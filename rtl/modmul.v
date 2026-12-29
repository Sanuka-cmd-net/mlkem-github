// modmul.v  -  modular multiplier:  y = (x * k) mod 3329
//
// Inputs x and k must both be smaller than 3329 (12-bit numbers).
// Fully pipelined: a new pair can be given every clock, the answer for a
// pair appears 4 clocks later.
//
// Method (Barrett reduction), 4 pipeline stages:
//   stage 1 : p  = x * k                      (24-bit product, smaller than 3329*3329)
//   stage 2 : qe = (p * 5039) >> 24           (guess of p / 3329, 5039 = floor(2^24 / 3329))
//   stage 3 : r  = p - qe * 3329              (remainder guess, always smaller than 2*3329)
//   stage 4 : y  = (r >= 3329) ? r - 3329 : r (one correction step)
// The Python check showed r is never 2*3329 or more, so ONE correction is enough.
module modmul (
    input  wire        clk,
    input  wire [11:0] x,
    input  wire [11:0] k,
    output reg  [11:0] y
);
    localparam [11:0] Q = 12'd3329;
    localparam [12:0] M = 13'd5039;

    // stage 1
    reg [23:0] p1;
    always @(posedge clk) p1 <= x * k;

    // stage 2
    reg  [23:0] p2;
    reg  [12:0] qe;
    wire [36:0] pm = p1 * M;
    always @(posedge clk) begin
        p2 <= p1;
        qe <= pm[36:24];
    end

    // stage 3
    reg  [13:0] r3;
    wire [24:0] qq = qe * Q;
    always @(posedge clk) r3 <= p2 - qq[23:0];

    // stage 4
    always @(posedge clk) y <= (r3 >= {2'b00, Q}) ? (r3 - {2'b00, Q}) : r3[11:0];
endmodule
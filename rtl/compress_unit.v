// compress_unit.v  -  Compress_d (FIPS 203 Eq. 4.7):  y = round(2^d / 3329 * x) mod 2^d
//
// The exact rule is   y = floor( (x * 2^d + 1664) / 3329 )  mod 2^d.
// The division by 3329 is done with a multiplication and a shift:
//     floor(t / 3329) = (t * 161271) >> 29        (checked for every x and every d in Python)
// d can be 1, 4, 5, 10 or 11 (the values ML-KEM uses).  x must be smaller than 3329.
// The answer appears 1 clock after the input.
module compress_unit (
    input  wire        clk,
    input  wire [3:0]  d,
    input  wire [11:0] x,
    output reg  [10:0] y
);
    wire [22:0] t    = ({11'd0, x} << d) + 23'd1664;       // x * 2^d + 3329/2 (rounded down)
    wire [40:0] prod = t * 18'd161271;
    wire [11:0] qt   = prod[40:29];                         // t / 3329
    wire [10:0] mask = (11'd1 << d) - 11'd1;                // keep only d bits

    always @(posedge clk) y <= qt[10:0] & mask;
endmodule
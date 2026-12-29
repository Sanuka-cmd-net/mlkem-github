// decompress_unit.v  -  Decompress_d (FIPS 203 Eq. 4.8):  x = round(3329 / 2^d * y)
//
// The exact rule is   x = (y * 3329 + 2^(d-1)) >> d.   y has d bits (d = 1, 4, 5, 10 or 11).
// The answer appears 1 clock after the input.
module decompress_unit (
    input  wire        clk,
    input  wire [3:0]  d,
    input  wire [10:0] y,
    output reg  [11:0] x
);
    wire [22:0] p = {12'd0, y} * 12'd3329 + (23'd1 << (d - 4'd1));

    always @(posedge clk) x <= p >> d;
endmodule
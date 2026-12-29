// poly_addsub.v  -  one number pair per clock:  y = (a + b) mod 3329   or   y = (a - b) mod 3329
// op = 0 : add      op = 1 : subtract      a and b must be smaller than 3329.
// The answer appears 1 clock after the input.
module poly_addsub (
    input  wire        clk,
    input  wire        op,
    input  wire [11:0] a,
    input  wire [11:0] b,
    output reg  [11:0] y
);
    localparam [12:0] Q = 13'd3329;

    wire [12:0] s  = {1'b0, a} + {1'b0, b};                              // up to 6656
    wire [12:0] sm = (s >= Q) ? (s - Q) : s;                             // add, reduced
    wire [12:0] dm = (a >= b) ? ({1'b0, a} - {1'b0, b})
                              : ({1'b0, a} + Q - {1'b0, b});             // subtract, reduced

    always @(posedge clk) y <= op ? dm[11:0] : sm[11:0];
endmodule
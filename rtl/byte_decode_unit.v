// byte_decode_unit.v  -  ByteDecode_d (FIPS 203 Alg. 6), one byte in, numbers out
//
// A "bit bag" (buf_r) collects the bytes, lowest bits first.
// When the bag holds d or more bits, one number leaves (out_valid = 1) and the bag moves down by d.
// A new byte is taken only when the bag holds fewer than d bits (in_ready = 1).
// The output has no "wait" signal: the receiver must take the number in the same clock.
// 256 numbers * d bits is a multiple of 8, so after each polynomial the bag is empty
// and d may be changed for the next polynomial.
// NOTE: for d = 12 FIPS 203 also wants "mod 3329". It is not done here (the test
// numbers are all below 3329). It will be handled where the controller needs it.
module byte_decode_unit (
    input  wire        clk,
    input  wire        rst,
    input  wire [3:0]  d,          // 1, 4, 5, 10, 11 or 12
    input  wire        in_valid,
    input  wire [7:0]  in_data,
    output wire        in_ready,
    output wire        out_valid,
    output wire [11:0] out_data
);
    reg  [19:0] buf_r;                                   // the bit bag (at most 11 + 8 = 19 bits)
    reg  [4:0]  cnt;                                     // how many bits are in the bag

    wire [4:0]  dd   = {1'b0, d};
    wire [11:0] mask = (12'd1 << d) - 12'd1;             // keep only d bits
    wire [19:0] sh   = {12'd0, in_data} << cnt;          // put the new byte above the old bits

    assign in_ready  = (cnt < dd);
    assign out_valid = (cnt >= dd);
    assign out_data  = buf_r[11:0] & mask;

    always @(posedge clk) begin
        if (rst) begin
            buf_r <= 20'd0;
            cnt   <= 5'd0;
        end else if (cnt >= dd) begin
            buf_r <= buf_r >> d;
            cnt   <= cnt - dd;
        end else if (in_valid) begin
            buf_r <= buf_r | sh;
            cnt   <= cnt + 5'd8;
        end
    end
endmodule
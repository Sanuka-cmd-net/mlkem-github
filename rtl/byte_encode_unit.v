// byte_encode_unit.v  -  ByteEncode_d (FIPS 203 Alg. 5), one number in, bytes out
//
// A "bit bag" (buf) collects the d-bit numbers, lowest bits first.
// When the bag holds 8 or more bits, one byte leaves (out_valid = 1) and the bag moves down by 8.
// A new number is taken only when the bag holds fewer than 8 bits (in_ready = 1).
// The output has no "wait" signal: the receiver must take the byte in the same clock.
// 256 numbers * d bits is always a multiple of 8, so after each polynomial the bag is empty
// and d may be changed for the next polynomial.
module byte_encode_unit (
    input  wire        clk,
    input  wire        rst,
    input  wire [3:0]  d,          // 1, 4, 5, 10, 11 or 12
    input  wire        in_valid,
    input  wire [11:0] in_data,
    output wire        in_ready,
    output wire        out_valid,
    output wire [7:0]  out_data
);
    reg  [19:0] buf_r;                                   // the bit bag (at most 7 + 12 = 19 bits)
    reg  [4:0]  cnt;                                     // how many bits are in the bag

    wire [11:0] m  = in_data & ((12'd1 << d) - 12'd1);   // keep only d bits
    wire [19:0] sh = {8'd0, m} << cnt;                   // put the new number above the old bits

    assign in_ready  = (cnt < 5'd8);
    assign out_valid = (cnt >= 5'd8);
    assign out_data  = buf_r[7:0];

    always @(posedge clk) begin
        if (rst) begin
            buf_r <= 20'd0;
            cnt   <= 5'd0;
        end else if (cnt >= 5'd8) begin
            buf_r <= buf_r >> 8;
            cnt   <= cnt - 5'd8;
        end else if (in_valid) begin
            buf_r <= buf_r | sh;
            cnt   <= cnt + {1'b0, d};
        end
    end
endmodule
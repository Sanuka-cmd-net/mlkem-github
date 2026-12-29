// ntt_addr_gen.v  -  address generator for the NTT (purely combinational)
//
// Inputs : inv  = 0 forward NTT, 1 inverse NTT
//          s    = stage number 1..7, the two coefficients of a butterfly are 2^s apart
//                 (forward goes s = 7 down to 1, inverse goes s = 1 up to 7)
//          p    = butterfly number inside the stage, 0..127
// Outputs: addr_a, addr_b = the two coefficient numbers (0..255)
//          zidx           = entry of the zeta table
//          scale          = 1 in the last stage of the inverse NTT (then zidx = 0)
module ntt_addr_gen (
    input  wire        inv,
    input  wire [2:0]  s,
    input  wire [6:0]  p,
    output wire [7:0]  addr_a,
    output wire [7:0]  addr_b,
    output wire [6:0]  zidx,
    output wire        scale
);
    wire [7:0] p8       = {1'b0, p};
    wire [7:0] one_s    = 8'd1 << s;              // 2^s : distance between a and b
    wire [7:0] low_mask = one_s - 8'd1;           // 2^s - 1
    wire [7:0] blk      = p8 >> s;                // which block of the stage we are in

    // a = (block number, then a 0 bit, then position inside block)
    assign addr_a = (blk << ({1'b0, s} + 4'd1)) | (p8 & low_mask);
    assign addr_b = addr_a | one_s;

    // zeta number: forward counts up from 2^(7-s), inverse counts down from 2^(8-s)-1
    wire [7:0] zi_fwd = (8'd1 << (4'd7 - {1'b0, s})) + blk;
    wire [7:0] zi_inv = (8'd1 << (4'd8 - {1'b0, s})) - 8'd1 - blk;

    assign scale = inv & (s == 3'd7);
    assign zidx  = scale ? 7'd0 : (inv ? zi_inv[6:0] : zi_fwd[6:0]);
endmodule
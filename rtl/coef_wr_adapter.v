// coef_wr_adapter.v  -  turns "one number at a time" (sampler output) into poly_mem write signals
// poly_mem stores pairs: { odd number [23:12], even number [11:0] }, address = slot*128 + pair.
// out_idx is the number's position (0..255) inside its polynomial; slot says which polynomial.
// Even position -> write the even half, odd position -> write the odd half.
// ASSUMPTION: out_idx belongs to the same out_data / out_valid (checked later when the
// real sample_ntt is connected).
module coef_wr_adapter (
    input  wire [4:0]  slot,
    input  wire        out_valid,
    input  wire [11:0] out_data,
    input  wire [7:0]  out_idx,
    output wire        we_e,
    output wire        we_o,
    output wire [11:0] w_addr,
    output wire [23:0] w_data
);
    assign w_addr = {slot, out_idx[7:1]};
    assign we_e   = out_valid & ~out_idx[0];
    assign we_o   = out_valid &  out_idx[0];
    assign w_data = {out_data, out_data};      // the enable picks which half is really written
endmodule
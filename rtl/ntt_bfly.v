// ntt_bfly.v  -  NTT butterfly, one result pair per clock, answer after 6 clocks
//
//   mode 0 (inv=0)            : t  = zeta*b       a' = a + t        b' = a - t
//   mode 1 (inv=1, scale=0)   : a' = a + b        b' = zeta*(b - a)
//   mode 2 (inv=1, scale=1)   : a' = 3303*(a+b)   b' = zeta*(b - a)
// (all arithmetic is mod 3329; a, b, zeta must be smaller than 3329)
//
// Pipeline:  1 clock  : pre add/subtract
//            4 clocks : two modmul units (A and B)
//            1 clock  : post add/subtract, output register
module ntt_bfly (
    input  wire        clk,
    input  wire        inv,
    input  wire        scale,
    input  wire [11:0] a,
    input  wire [11:0] b,
    input  wire [11:0] zeta,
    output reg  [11:0] a_out,
    output reg  [11:0] b_out
);
    localparam [11:0] Q = 12'd3329;

    // ---- pre add / subtract (comb) ----
    wire [12:0] sum_ab  = {1'b0, a} + {1'b0, b};
    wire [11:0] s_mod   = (sum_ab >= {1'b0, Q}) ? (sum_ab - {1'b0, Q}) : sum_ab[11:0];
    wire [12:0] diff_ba = {1'b0, b} - {1'b0, a};
    wire [11:0] d_mod   = diff_ba[12] ? (diff_ba + {1'b0, Q}) : diff_ba[11:0];

    // ---- stage P: choose what goes into the two multipliers ----
    reg [11:0] ma_x, ma_k, mb_x, mb_k;
    reg        p_inv;
    always @(posedge clk) begin
        ma_x  <= inv ? d_mod : b;            // A: forward zeta*b, inverse zeta*(b-a)
        ma_k  <= zeta;
        mb_x  <= inv ? s_mod : a;            // B: inverse (a+b)*scale, forward just passes a
        mb_k  <= (inv & scale) ? 12'd3303 : 12'd1;
        p_inv <= inv;
    end

    // ---- two multipliers (4 clocks) ----
    wire [11:0] ya, yb;
    modmul u_mul_a (.clk(clk), .x(ma_x), .k(ma_k), .y(ya));
    modmul u_mul_b (.clk(clk), .x(mb_x), .k(mb_k), .y(yb));

    // the mode bit must wait 4 clocks too
    reg [3:0] inv_d;
    always @(posedge clk) inv_d <= {inv_d[2:0], p_inv};

    // ---- stage O: post add / subtract ----
    wire [12:0] f_sum  = {1'b0, yb} + {1'b0, ya};
    wire [11:0] f_a    = (f_sum >= {1'b0, Q}) ? (f_sum - {1'b0, Q}) : f_sum[11:0];
    wire [12:0] f_diff = {1'b0, yb} - {1'b0, ya};
    wire [11:0] f_b    = f_diff[12] ? (f_diff + {1'b0, Q}) : f_diff[11:0];

    always @(posedge clk) begin
        a_out <= inv_d[3] ? yb : f_a;        // inverse: a' = yb ; forward: a + t
        b_out <= inv_d[3] ? ya : f_b;        // inverse: b' = ya ; forward: a - t
    end
endmodule
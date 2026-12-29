// poly_mac.v  -  multiply-accumulate engine for NTT-domain polynomials stored in poly_mem
//
//        dst  =  (a * b)  [ + c ]          (all slots of poly_mem; * = multiply_ntts)
//
// How to use (when busy = 0):
//   put the slot numbers on src_a, src_b, src_c, dst and use_c (1 = add c, 0 = product only),
//   pulse go for one clock; wait until busy = 0 again. One run = 128 pairs = about 136 clocks.
// dst may be the same slot as src_a, src_b or src_c (in-place is safe).
// The memory is NOT inside: connect the ports below to poly_mem (read ports A, B, C, and
// the single write port). The write port is only active while busy = 1.
// Needs poly_basemul_unit.v and poly_addsub.v.
//
// Timing (n = clock in which the addresses of a pair are given):
//   n    : ra_addr / rb_addr
//   n+1  : data arrives, goes into poly_basemul_unit (6 clocks)
//   n+6  : rc_addr (the number to add)
//   n+7  : product and c data meet in poly_addsub
//   n+8  : write the sum into dst
module poly_mac (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        go,
    input  wire [4:0]  src_a,
    input  wire [4:0]  src_b,
    input  wire [4:0]  src_c,
    input  wire [4:0]  dst,
    input  wire        use_c,
    output wire        busy,
    // poly_mem read ports
    output wire [11:0] ra_addr,
    output wire [11:0] rb_addr,
    output wire [11:0] rc_addr,
    input  wire [23:0] ra_data,
    input  wire [23:0] rb_data,
    input  wire [23:0] rc_data,
    // poly_mem write port
    output wire        we_e,
    output wire        we_o,
    output wire [11:0] w_addr,
    output wire [23:0] w_data
);
    reg        issuing;
    reg [6:0]  ic;                    // pair number being issued (0..127)
    reg [4:0]  a_r, b_r, c_r, d_r;
    reg        usec_r;
    reg [7:0]  vp;                    // vp[k] = "a valid pair was issued k+1 clocks ago"
    reg [6:0]  idx_d [0:7];           // idx_d[k] = its pair number, k+1 clocks later
    integer    k;

    assign busy = issuing | (|vp);

    always @(posedge clk) begin
        if (!rst_n) begin
            issuing <= 1'b0;
            ic      <= 7'd0;
            vp      <= 8'd0;
            for (k = 0; k < 8; k = k + 1) idx_d[k] <= 7'd0;
        end else begin
            vp       <= {vp[6:0], issuing};
            idx_d[0] <= ic;
            for (k = 1; k < 8; k = k + 1) idx_d[k] <= idx_d[k-1];

            if (go && !busy) begin
                a_r     <= src_a;
                b_r     <= src_b;
                c_r     <= src_c;
                d_r     <= dst;
                usec_r  <= use_c;
                issuing <= 1'b1;
                ic      <= 7'd0;
            end else if (issuing) begin
                ic <= ic + 7'd1;
                if (ic == 7'd127) issuing <= 1'b0;
            end
        end
    end

    assign ra_addr = {a_r, ic};
    assign rb_addr = {b_r, ic};
    assign rc_addr = {c_r, idx_d[5]};

    wire [23:0] acc = usec_r ? rc_data : 24'd0;

    wire [11:0] p0, p1;
    poly_basemul_unit u_bm (
        .clk(clk), .rst(~rst_n), .in_valid(vp[0]),
        .a0(ra_data[11:0]), .a1(ra_data[23:12]),
        .b0(rb_data[11:0]), .b1(rb_data[23:12]),
        .out_valid(), .c0(p0), .c1(p1)
    );

    wire [11:0] y0, y1;
    poly_addsub u_ae (.clk(clk), .op(1'b0), .a(p0), .b(acc[11:0]),  .y(y0));
    poly_addsub u_ao (.clk(clk), .op(1'b0), .a(p1), .b(acc[23:12]), .y(y1));

    assign we_e   = vp[7];
    assign we_o   = vp[7];
    assign w_addr = {d_r, idx_d[7]};
    assign w_data = {y1, y0};
endmodule
// poly_add_unit.v  -  dst = a + b   (sub = 0)   or   dst = a - b   (sub = 1),  mod 3329
// for two polynomials stored in poly_mem.
//
// How to use (when busy = 0): put src_a, src_b, dst and sub on the inputs, pulse go for one
// clock; wait until busy = 0 again (about 131 clocks).  dst may be the same slot as a source.
// Connect the ports to poly_mem (read ports A and B, the write port).  Needs poly_addsub.v.
//
// Timing: clock n: address of pair i  ->  n+1: data goes into poly_addsub  ->  n+2: write.
module poly_add_unit (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        go,
    input  wire        sub,
    input  wire [4:0]  src_a,
    input  wire [4:0]  src_b,
    input  wire [4:0]  dst,
    output wire        busy,
    output wire [11:0] ra_addr,
    output wire [11:0] rb_addr,
    input  wire [23:0] ra_data,
    input  wire [23:0] rb_data,
    output wire        we_e,
    output wire        we_o,
    output wire [11:0] w_addr,
    output wire [23:0] w_data
);
    reg       issuing;
    reg [6:0] ic, i1, i2;              // pair number now, 1 clock ago, 2 clocks ago
    reg       v1, v2;
    reg [4:0] a_r, b_r, d_r;
    reg       sub_r;

    assign busy = issuing | v1 | v2;

    always @(posedge clk) begin
        if (!rst_n) begin
            issuing <= 1'b0;
            ic      <= 7'd0;
            v1      <= 1'b0;
            v2      <= 1'b0;
        end else begin
            v1 <= issuing;    i1 <= ic;
            v2 <= v1;         i2 <= i1;
            if (go && !busy) begin
                a_r     <= src_a;
                b_r     <= src_b;
                d_r     <= dst;
                sub_r   <= sub;
                ic      <= 7'd0;
                issuing <= 1'b1;
            end else if (issuing) begin
                ic <= ic + 7'd1;
                if (ic == 7'd127) issuing <= 1'b0;
            end
        end
    end

    assign ra_addr = {a_r, ic};
    assign rb_addr = {b_r, ic};

    wire [11:0] y0, y1;
    poly_addsub u_even (.clk(clk), .op(sub_r), .a(ra_data[11:0]),  .b(rb_data[11:0]),  .y(y0));
    poly_addsub u_odd  (.clk(clk), .op(sub_r), .a(ra_data[23:12]), .b(rb_data[23:12]), .y(y1));

    assign we_e   = v2;
    assign we_o   = v2;
    assign w_addr = {d_r, i2};
    assign w_data = {y1, y0};
endmodule
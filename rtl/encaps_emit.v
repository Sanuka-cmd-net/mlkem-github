// encaps_emit.v  -  one polynomial of poly_mem  ->  ByteEncode_d( Compress_d( . ) )  bytes
//
// How to use (when busy = 0): put slot and d (1, 4, 5, 10 or 11) on the inputs, pulse go for
// one clock.  32*d bytes come out: one byte on every clock where out_valid = 1.
// NO "wait" signal: the receiver must take every byte.  busy = 0 after the last byte.
// Connect ra_addr / ra_data to poly_mem read port A.  Needs compress_unit.v, byte_encode_unit.v.
module encaps_emit (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        go,
    input  wire [4:0]  slot,
    input  wire [3:0]  d,
    output wire        busy,
    output wire [11:0] ra_addr,
    input  wire [23:0] ra_data,
    output wire        out_valid,
    output wire [7:0]  out_data
);
    localparam [2:0] S_IDLE = 3'd0, S_FETCH = 3'd1, S_FWAIT = 3'd2,
                     S_COMP = 3'd3, S_PUSH  = 3'd4, S_DRAIN = 3'd5;

    reg [2:0]  st;
    reg [4:0]  slot_r;
    reg [3:0]  d_r;
    reg [7:0]  n;                       // number 0..255
    reg [23:0] pair;                    // the two numbers read from poly_mem

    wire [11:0] x = n[0] ? pair[23:12] : pair[11:0];
    wire [10:0] y;                      // compressed number (1 clock after x)

    compress_unit u_cmp (.clk(clk), .d(d_r), .x(x), .y(y));

    wire enc_in_ready;
    byte_encode_unit u_enc (
        .clk(clk), .rst(~rst_n), .d(d_r), .in_valid(st == S_PUSH),
        .in_data({1'b0, y}), .in_ready(enc_in_ready),
        .out_valid(out_valid), .out_data(out_data));

    assign ra_addr = {slot_r, n[7:1]};
    assign busy    = (st != S_IDLE);

    always @(posedge clk) begin
        if (!rst_n) begin
            st <= S_IDLE;
            n  <= 8'd0;
        end else begin
            case (st)
                S_IDLE:  if (go) begin
                             slot_r <= slot;
                             d_r    <= d;
                             n      <= 8'd0;
                             st     <= S_FETCH;
                         end
                S_FETCH: st <= S_FWAIT;                       // address is on ra_addr now
                S_FWAIT: begin pair <= ra_data; st <= S_COMP; end
                S_COMP:  st <= S_PUSH;                        // compress_unit works
                S_PUSH:  if (enc_in_ready) begin
                             if (n == 8'd255) st <= S_DRAIN;
                             else begin
                                 n  <= n + 8'd1;
                                 st <= n[0] ? S_FETCH : S_COMP;
                             end
                         end
                S_DRAIN: if (!out_valid) st <= S_IDLE;        // all bytes have left
                default: st <= S_IDLE;
            endcase
        end
    end
endmodule
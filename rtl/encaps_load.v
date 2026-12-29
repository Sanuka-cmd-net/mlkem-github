// encaps_load.v  -  puts the inputs of Encaps into poly_mem
//
//   ek bytes (384*k + 32)  ->  t_hat[i] in slot 24+i   (ByteDecode_12)   and   rho
//   m (32 bytes)           ->  mu = Decompress_1(ByteDecode_1(m)) in slot 29
//
// How to use (when busy = 0): put k and m on the inputs, pulse go for one clock. Then send the
// ek bytes: in_valid / in_data; a byte is taken on a clock where in_valid = 1 AND in_ready = 1.
// busy = 0 again when everything is in the memory.
// ek_bad = 1 if some number in ek was 3329 or more (FIPS 203 says: such a key must be refused).
// m and rho: BYTE 0 AT THE TOP.   Needs byte_decode_unit.v.
module encaps_load (
    input  wire         clk,
    input  wire         rst_n,
    input  wire         go,
    input  wire [7:0]   k,
    input  wire [255:0] m,
    input  wire         in_valid,
    input  wire [7:0]   in_data,
    output wire         in_ready,
    output reg  [255:0] rho,
    output reg          ek_bad,
    output wire         busy,
    // poly_mem write port
    output wire         we_e,
    output wire         we_o,
    output wire [11:0]  w_addr,
    output wire [23:0]  w_data
);
    localparam [1:0] S_IDLE = 2'd0, S_POLY = 2'd1, S_RHO = 2'd2, S_MU = 2'd3;
    localparam [4:0] MU_SLOT = 5'd29;

    reg [1:0]   st;
    reg [2:0]   k_r;
    reg [1:0]   pi;                     // polynomial 0..k-1
    reg [7:0]   n;                      // number 0..255 inside the polynomial
    reg [4:0]   rc;                     // rho byte counter
    reg [255:0] m_r;

    wire        dec_in_ready, dec_valid;
    wire [11:0] dec_data;

    byte_decode_unit u_dec (
        .clk(clk), .rst(!rst_n || st == S_IDLE), .d(4'd12),
        .in_valid(st == S_POLY && in_valid), .in_data(in_data), .in_ready(dec_in_ready),
        .out_valid(dec_valid), .out_data(dec_data));

    assign in_ready = (st == S_POLY && dec_in_ready) || (st == S_RHO);
    assign busy     = (st != S_IDLE);

    // message bit number n: byte n/8 (byte 0 at the top), bit n%8 (lowest first)
    wire [7:0]  mpos = {5'd31 - n[7:3], n[2:0]};
    wire [11:0] mu   = m_r[mpos] ? 12'd1665 : 12'd0;

    wire        wr    = (st == S_POLY && dec_valid) || (st == S_MU);
    wire [11:0] value = (st == S_MU) ? mu : dec_data;
    wire [4:0]  slot  = (st == S_MU) ? MU_SLOT : (5'd24 + {3'b000, pi});

    assign we_e   = wr & ~n[0];
    assign we_o   = wr &  n[0];
    assign w_addr = {slot, n[7:1]};
    assign w_data = {value, value};

    always @(posedge clk) begin
        if (!rst_n) begin
            st     <= S_IDLE;
            ek_bad <= 1'b0;
            rho    <= 256'd0;
            pi     <= 2'd0;
            n      <= 8'd0;
            rc     <= 5'd0;
        end else begin
            case (st)
                S_IDLE: if (go) begin
                            k_r    <= k[2:0];
                            m_r    <= m;
                            pi     <= 2'd0;
                            n      <= 8'd0;
                            rc     <= 5'd0;
                            ek_bad <= 1'b0;
                            st     <= S_POLY;
                        end
                S_POLY: if (dec_valid) begin
                            if (dec_data >= 12'd3329) ek_bad <= 1'b1;
                            n <= n + 8'd1;                       // wraps to 0 after 255
                            if (n == 8'd255) begin
                                if ({1'b0, pi} == k_r - 3'd1) st <= S_RHO;
                                else                          pi <= pi + 2'd1;
                            end
                        end
                S_RHO:  if (in_valid) begin
                            rho <= {rho[247:0], in_data};
                            rc  <= rc + 5'd1;
                            if (rc == 5'd31) st <= S_MU;
                        end
                S_MU:   begin
                            n <= n + 8'd1;
                            if (n == 8'd255) st <= S_IDLE;
                        end
            endcase
        end
    end
endmodule
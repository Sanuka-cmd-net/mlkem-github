// decaps_load.v  -  puts the inputs of Decaps into poly_mem
//
// Byte stream, in this order:   dk (768*k + 96 bytes), then c (the ciphertext)
//   dk_pke -> s_hat[j]  slot 0+j      (ByteDecode_12)
//   ek     -> t_hat[i]  slot 24+i     (ByteDecode_12)   and rho
//   H(ek)  -> h         z -> z
//   c1     -> u[i]      slot 4+i      (Decompress_du(ByteDecode_du))
//   c2     -> v         slot 8        (Decompress_dv(ByteDecode_dv))
// Second job (used after decryption):  go_mu + m  ->  mu = Decompress_1(m) in slot 29.
//
// How to use (when busy = 0): put k on the input, pulse go, send the bytes (a byte is taken
// when in_valid = 1 and in_ready = 1), wait until busy = 0.
// is_ek = 1 while the byte being taken belongs to ek (ek_last: its last byte);
// is_c  = 1 while it belongs to c (c_last: its last byte).
// rho, h, z, m: BYTE 0 AT THE TOP.   Needs byte_decode_unit.v and decompress_unit.v.
module decaps_load (
    input  wire         clk,
    input  wire         rst_n,
    input  wire         go,
    input  wire         go_mu,
    input  wire [7:0]   k,
    input  wire [255:0] m,
    input  wire         in_valid,
    input  wire [7:0]   in_data,
    output wire         in_ready,
    output wire         is_ek,
    output wire         ek_last,
    output wire         is_c,
    output wire         c_last,
    output reg  [255:0] rho,
    output reg  [255:0] h,
    output reg  [255:0] z,
    output wire         busy,
    // poly_mem write port
    output wire         we_e,
    output wire         we_o,
    output wire [11:0]  w_addr,
    output wire [23:0]  w_data
);
    localparam [3:0] S_IDLE = 4'd0, S_S = 4'd1, S_T = 4'd2, S_RHO = 4'd3, S_H = 4'd4,
                     S_Z    = 4'd5, S_U = 4'd6, S_V = 4'd7, S_MU  = 4'd8, S_END = 4'd9;

    reg [3:0]   st;
    reg [2:0]   k_r;
    reg [1:0]   pi;                     // polynomial 0..k-1
    reg [7:0]   n;                      // number 0..255 inside the polynomial
    reg [4:0]   rc;                     // byte counter for rho, h, z
    reg [7:0]   vc;                     // byte counter of c2
    reg [255:0] m_r;

    wire [3:0] du     = (k_r == 3'd4) ? 4'd11 : 4'd10;
    wire [3:0] dv     = (k_r == 3'd4) ? 4'd5  : 4'd4;
    wire [3:0] d_now  = (st == S_U) ? du : (st == S_V) ? dv : 4'd12;
    wire       poly   = (st == S_S) || (st == S_T) || (st == S_U) || (st == S_V);
    wire       raw    = (st == S_RHO) || (st == S_H) || (st == S_Z);
    wire       last_p = ({1'b0, pi} == k_r - 3'd1);

    wire        dec_in_ready, dec_valid;
    wire [11:0] dec_data;

    byte_decode_unit u_dec (
        .clk(clk), .rst(!rst_n || st == S_IDLE), .d(d_now),
        .in_valid(poly && in_valid), .in_data(in_data), .in_ready(dec_in_ready),
        .out_valid(dec_valid), .out_data(dec_data));

    assign in_ready = (poly && dec_in_ready) || raw;
    assign busy     = (st != S_IDLE);

    wire take    = in_valid && in_ready;
    assign is_ek   = take && (st == S_T || st == S_RHO);
    assign ek_last = take && (st == S_RHO) && (rc == 5'd31);
    assign is_c    = take && (st == S_U || st == S_V);
    assign c_last  = take && (st == S_V) && (vc == ((k_r == 3'd4) ? 8'd159 : 8'd127));

    // message bit number n: byte n/8 (byte 0 at the top), bit n%8 (lowest first)
    wire [7:0] mpos = {5'd31 - n[7:3], n[2:0]};

    // ---- one clock pipeline: decompress_unit needs one clock, so every write waits one ----
    reg         w_v, w_cmp;
    reg [4:0]   w_slot;
    reg [7:0]   w_n;
    reg [11:0]  w_plain;
    wire [11:0] w_dx;

    decompress_unit u_dcp (.clk(clk), .d(d_now), .y(dec_data[10:0]), .x(w_dx));

    wire [11:0] value = w_cmp ? w_dx : w_plain;
    assign we_e   = w_v & ~w_n[0];
    assign we_o   = w_v &  w_n[0];
    assign w_addr = {w_slot, w_n[7:1]};
    assign w_data = {value, value};

    wire num = (poly && dec_valid) || (st == S_MU);     // a number is ready in this clock

    always @(posedge clk) begin
        w_v     <= rst_n && num;
        w_cmp   <= (st == S_U) || (st == S_V);
        w_n     <= n;
        w_plain <= (st == S_MU) ? (m_r[mpos] ? 12'd1665 : 12'd0) : dec_data;
        w_slot  <= (st == S_S) ? {3'b000, pi} :
                   (st == S_T) ? (5'd24 + {3'b000, pi}) :
                   (st == S_U) ? (5'd4  + {3'b000, pi}) :
                   (st == S_V) ? 5'd8 : 5'd29;

        if (!rst_n) begin
            st  <= S_IDLE;
            pi  <= 2'd0;
            n   <= 8'd0;
            rc  <= 5'd0;
            vc  <= 8'd0;
            rho <= 256'd0;
            h   <= 256'd0;
            z   <= 256'd0;
        end else begin
            if (num) n <= n + 8'd1;                      // wraps to 0 after 255
            case (st)
                S_IDLE: begin
                    pi <= 2'd0;
                    n  <= 8'd0;
                    rc <= 5'd0;
                    vc <= 8'd0;
                    if (go)         begin k_r <= k[2:0]; st <= S_S; end
                    else if (go_mu) begin m_r <= m;      st <= S_MU; end
                end
                S_S: if (dec_valid && n == 8'd255) begin
                         if (last_p) begin pi <= 2'd0; st <= S_T; end
                         else pi <= pi + 2'd1;
                     end
                S_T: if (dec_valid && n == 8'd255) begin
                         if (last_p) begin pi <= 2'd0; st <= S_RHO; end
                         else pi <= pi + 2'd1;
                     end
                S_RHO: if (in_valid) begin
                           rho <= {rho[247:0], in_data};
                           rc  <= rc + 5'd1;                 // wraps to 0 after 31
                           if (rc == 5'd31) st <= S_H;
                       end
                S_H:   if (in_valid) begin
                           h  <= {h[247:0], in_data};
                           rc <= rc + 5'd1;
                           if (rc == 5'd31) st <= S_Z;
                       end
                S_Z:   if (in_valid) begin
                           z  <= {z[247:0], in_data};
                           rc <= rc + 5'd1;
                           if (rc == 5'd31) st <= S_U;
                       end
                S_U: if (dec_valid && n == 8'd255) begin
                         if (last_p) st <= S_V;
                         else pi <= pi + 2'd1;
                     end
                S_V: begin
                         if (take) vc <= vc + 8'd1;
                         if (dec_valid && n == 8'd255) st <= S_END;
                     end
                S_MU:  if (n == 8'd255) st <= S_END;
                S_END: st <= S_IDLE;                         // the last write happens here
                default: st <= S_IDLE;
            endcase
        end
    end
endmodule
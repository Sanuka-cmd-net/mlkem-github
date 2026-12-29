// keygen_out.v  -  turns the finished KeyGen result (poly_mem) into the key bytes
//
//   sel = 0 : ek = ByteEncode12(t_hat[0]) || ... || ByteEncode12(t_hat[k-1]) || rho   (384*k + 32 bytes)
//   sel = 1 : dk = ByteEncode12(s_hat[0]) || ... || ByteEncode12(s_hat[k-1])          (384*k bytes)
//
// How to use (when busy = 0, and keygen_core is finished):
//   put sel, k and rho on the inputs, pulse go for one clock.
//   Then bytes come out: a byte is on out_data in every clock where out_valid = 1;
//   out_last = 1 together with the very last byte. NO "wait" signal: the receiver must take
//   every byte in the clock it is shown. busy = 0 again after the last byte.
// xr_addr / xr_data connect to keygen_core (xr_addr / xr_data) - poly_mem read port A.
// poly_mem slots: s_hat[j] = 16 + j,  t_hat[i] = 24 + i.   Needs byte_encode_unit.v.
module keygen_out (
    input  wire         clk,
    input  wire         rst_n,
    input  wire         go,
    input  wire         sel,
    input  wire [7:0]   k,
    input  wire [255:0] rho,
    output wire [11:0]  xr_addr,
    input  wire [23:0]  xr_data,
    output wire         busy,
    output wire         out_valid,
    output wire [7:0]   out_data,
    output wire         out_last
);
    localparam [2:0] S_IDLE = 3'd0, S_FETCH = 3'd1, S_FWAIT = 3'd2,
                     S_PUSH = 3'd3, S_DRAIN = 3'd4, S_RHO   = 3'd5;

    reg [2:0]   st;
    reg         sel_r;
    reg [7:0]   k_r;
    reg [255:0] rho_sh;
    reg [1:0]   pi;                     // polynomial number 0..k-1
    reg [7:0]   n;                      // number (coefficient) 0..255 inside the polynomial
    reg [23:0]  pair;                   // the pair (2 numbers) fetched from poly_mem
    reg [4:0]   r;                      // rho byte counter
    reg [15:0]  obytes;                 // bytes sent so far

    wire [4:0] slot = (sel_r ? 5'd16 : 5'd24) + {3'b000, pi};
    assign xr_addr  = {slot, n[7:1]};

    wire        enc_in_ready, enc_out_valid;
    wire [7:0]  enc_out_data;
    wire        push    = (st == S_PUSH);
    wire [11:0] enc_in  = n[0] ? pair[23:12] : pair[11:0];

    byte_encode_unit u_enc (.clk(clk), .rst(~rst_n), .d(4'd12), .in_valid(push),
                            .in_data(enc_in), .in_ready(enc_in_ready),
                            .out_valid(enc_out_valid), .out_data(enc_out_data));

    assign out_valid = enc_out_valid | (st == S_RHO);
    assign out_data  = (st == S_RHO) ? rho_sh[255:248] : enc_out_data;

    wire [15:0] kb    = ({8'd0, k_r} << 8) + ({8'd0, k_r} << 7);          // 384 * k
    wire [15:0] total = kb + (sel_r ? 16'd0 : 16'd32);
    assign out_last = out_valid && (obytes == total - 16'd1);

    assign busy = (st != S_IDLE);

    always @(posedge clk) begin
        if (!rst_n) begin
            st     <= S_IDLE;
            obytes <= 16'd0;
        end else begin
            if (out_valid) obytes <= obytes + 16'd1;
            case (st)
                S_IDLE: if (go) begin
                            sel_r  <= sel;
                            k_r    <= k;
                            rho_sh <= rho;
                            pi     <= 2'd0;
                            n      <= 8'd0;
                            obytes <= 16'd0;
                            st     <= S_FETCH;
                        end
                S_FETCH: st <= S_FWAIT;                       // address is on xr_addr now
                S_FWAIT: begin pair <= xr_data; st <= S_PUSH; end
                S_PUSH:  if (enc_in_ready) begin              // the encoder takes this number
                             if (n == 8'd255) st <= S_DRAIN;
                             else begin
                                 n  <= n + 8'd1;
                                 st <= n[0] ? S_FETCH : S_PUSH;   // odd one done -> next pair
                             end
                         end
                S_DRAIN: if (!enc_out_valid) begin            // all bytes of this polynomial left
                             if ({1'b0, pi} == k_r[2:0] - 3'd1) begin
                                 if (!sel_r) begin r <= 5'd0; st <= S_RHO; end
                                 else        st <= S_IDLE;
                             end else begin
                                 pi <= pi + 2'd1;
                                 n  <= 8'd0;
                                 st <= S_FETCH;
                             end
                         end
                S_RHO:   begin
                             rho_sh <= {rho_sh[247:0], 8'd0};
                             r      <= r + 5'd1;
                             if (r == 5'd31) st <= S_IDLE;
                         end
                default: st <= S_IDLE;
            endcase
        end
    end
endmodule
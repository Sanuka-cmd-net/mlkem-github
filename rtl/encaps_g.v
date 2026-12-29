// encaps_g.v  -  (K, r) = G( m || H(ek) ) = SHA3-512 of 64 bytes, using the SHARED keccak_sponge
//
// How to use (when busy = 0): put m and hek on the inputs, pulse go for one clock; wait until
// busy = 0 again.  key_k = the shared secret (first 32 bytes), r = the randomness (last 32).
// All 256-bit values have BYTE 0 AT THE TOP.
// While idle, sp_init, sp_in_valid, sp_in_fin and sp_out_ready are all 0.
module encaps_g (
    input  wire         clk,
    input  wire         rst_n,
    input  wire         go,
    input  wire [255:0] m,
    input  wire [255:0] hek,
    output reg  [255:0] key_k,
    output reg  [255:0] r,
    output wire         busy,
    // to / from the shared keccak_sponge
    output wire         sp_init,
    output wire [1:0]   sp_mode,
    input  wire         sp_init_ready,
    output wire         sp_in_valid,
    output wire [7:0]   sp_in_data,
    output wire         sp_in_fin,
    input  wire         sp_in_ready,
    input  wire         sp_out_valid,
    input  wire [7:0]   sp_out_data,
    output wire         sp_out_ready
);
    localparam [2:0] S_IDLE = 3'd0, S_INIT = 3'd1, S_SEND = 3'd2,
                     S_FIN  = 3'd3, S_READ = 3'd4;

    reg  [2:0]   state;
    reg  [255:0] m_r, h_r;
    reg  [5:0]   bcnt;                 // byte 0..63

    // bytes 0..31 come from m, 32..63 from H(ek)
    wire [7:0] sh = {(5'd31 - bcnt[4:0]), 3'b000};

    assign sp_init      = (state == S_INIT) && sp_init_ready;
    assign sp_mode      = 2'd1;                                   // SHA3-512
    assign sp_in_valid  = (state == S_SEND);
    assign sp_in_data   = bcnt[5] ? h_r[sh +: 8] : m_r[sh +: 8];
    assign sp_in_fin    = (state == S_FIN) && sp_in_ready;
    assign sp_out_ready = (state == S_READ);
    assign busy         = (state != S_IDLE);

    always @(posedge clk) begin
        if (!rst_n) begin
            state <= S_IDLE;
            bcnt  <= 6'd0;
            key_k <= 256'd0;
            r     <= 256'd0;
        end else begin
            case (state)
                S_IDLE: if (go) begin
                            m_r   <= m;
                            h_r   <= hek;
                            bcnt  <= 6'd0;
                            state <= S_INIT;
                        end
                S_INIT: if (sp_init_ready) state <= S_SEND;
                S_SEND: if (sp_in_ready) begin
                            bcnt <= bcnt + 6'd1;               // wraps to 0 after byte 63
                            if (bcnt == 6'd63) state <= S_FIN;
                        end
                S_FIN:  if (sp_in_ready) state <= S_READ;
                S_READ: if (sp_out_valid) begin
                            if (!bcnt[5]) key_k <= {key_k[247:0], sp_out_data};
                            else          r     <= {r[247:0],     sp_out_data};
                            bcnt <= bcnt + 6'd1;
                            if (bcnt == 6'd63) state <= S_IDLE;
                        end
                default: state <= S_IDLE;
            endcase
        end
    end
endmodule
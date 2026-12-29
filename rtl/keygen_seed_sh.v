// keygen_seed_sh.v  -  (rho, sigma) = SHA3-512( d || k ), using a SHARED keccak_sponge
//
// Same job as keygen_seed, but the sponge is outside (ports sp_*), so one sponge can
// serve all engines.  No reset of the sponge is needed: "init" clears its state.
// While this module is idle, sp_init, sp_in_valid, sp_in_fin and sp_out_ready are all 0.
// d, rho, sigma: BYTE 0 AT THE TOP.
module keygen_seed_sh (
    input  wire         clk,
    input  wire         rst_n,
    input  wire         go,
    input  wire [255:0] d,
    input  wire [7:0]   k,
    output reg  [255:0] rho,
    output reg  [255:0] sigma,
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
    reg  [255:0] d_r;
    reg  [7:0]   k_r;
    reg  [5:0]   bcnt;

    // seed byte b: b = 0..31 from d (byte 0 at the top), 32 = k
    wire [7:0] sh = {(5'd31 - bcnt[4:0]), 3'b000};

    assign sp_init      = (state == S_INIT) && sp_init_ready;
    assign sp_mode      = 2'd1;                                   // SHA3-512
    assign sp_in_valid  = (state == S_SEND);
    assign sp_in_data   = (bcnt < 6'd32) ? d_r[sh +: 8] : k_r;
    assign sp_in_fin    = (state == S_FIN) && sp_in_ready;
    assign sp_out_ready = (state == S_READ);
    assign busy         = (state != S_IDLE);

    always @(posedge clk) begin
        if (!rst_n) begin
            state <= S_IDLE;
            bcnt  <= 6'd0;
            rho   <= 256'd0;
            sigma <= 256'd0;
        end else begin
            case (state)
                S_IDLE: if (go) begin
                            d_r   <= d;
                            k_r   <= k;
                            bcnt  <= 6'd0;
                            state <= S_INIT;
                        end
                S_INIT: if (sp_init_ready) state <= S_SEND;       // waits if the sponge is still mixing
                S_SEND: if (sp_in_ready) begin
                            bcnt <= bcnt + 6'd1;
                            if (bcnt == 6'd32) state <= S_FIN;
                        end
                S_FIN:  if (sp_in_ready) begin
                            bcnt  <= 6'd0;                        // now counts the answer bytes
                            state <= S_READ;
                        end
                S_READ: if (sp_out_valid) begin
                            if (!bcnt[5]) rho   <= {rho[247:0],   sp_out_data};
                            else          sigma <= {sigma[247:0], sp_out_data};
                            bcnt <= bcnt + 6'd1;
                            if (bcnt == 6'd63) state <= S_IDLE;
                        end
                default: state <= S_IDLE;
            endcase
        end
    end
endmodule
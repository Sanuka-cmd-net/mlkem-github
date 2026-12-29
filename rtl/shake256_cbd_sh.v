// shake256_cbd_sh.v  -  CBD_eta( SHAKE256( sigma || N ) ) with a SHARED keccak_sponge
//
// Same job as shake256_cbd, but the sponge is outside (ports sp_*).
// No sub-reset: "init" clears the sponge and "start" restarts cbd_unit.
// While this module is idle, sp_init, sp_in_valid, sp_in_fin and sp_out_ready are all 0.
// sigma: BYTE 0 AT THE TOP.   eta3: 0 = eta 2, 1 = eta 3.
module shake256_cbd_sh (
    input  wire         clk,
    input  wire         rst_n,
    input  wire         go,
    input  wire [255:0] sigma,
    input  wire [7:0]   nbyte,
    input  wire         eta3,
    input  wire         out_ready,
    output wire         out_valid,
    output wire [11:0]  out_data,
    output wire [7:0]   out_idx,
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
                     S_FIN  = 3'd3, S_RUN  = 3'd4;

    reg  [2:0]   state;
    reg  [255:0] sig_r;
    reg  [7:0]   n_r;
    reg          eta3_r;
    reg  [5:0]   bcnt;                 // which of the 33 seed bytes is next

    // seed byte b: b = 0..31 from sigma (byte 0 at the top), 32 = N
    wire [7:0] sh = {(5'd31 - bcnt[4:0]), 3'b000};
    wire       c_in_ready, c_done;

    assign sp_init      = (state == S_INIT) && sp_init_ready;
    assign sp_mode      = 2'd3;                                   // SHAKE256
    assign sp_in_valid  = (state == S_SEND);
    assign sp_in_data   = (bcnt < 6'd32) ? sig_r[sh +: 8] : n_r;
    assign sp_in_fin    = (state == S_FIN) && sp_in_ready;
    assign sp_out_ready = (state == S_RUN) && c_in_ready;
    assign busy         = (state != S_IDLE);

    cbd_unit u_cbd (
        .clk(clk), .rst_n(rst_n),
        .start(sp_init), .eta3(eta3_r),
        .in_valid((state == S_RUN) && sp_out_valid), .in_data(sp_out_data), .in_ready(c_in_ready),
        .out_valid(out_valid), .out_data(out_data), .out_idx(out_idx),
        .out_ready(out_ready),
        .done(c_done)
    );

    always @(posedge clk) begin
        if (!rst_n) begin
            state <= S_IDLE;
            bcnt  <= 6'd0;
        end else begin
            case (state)
                S_IDLE: if (go) begin
                            sig_r  <= sigma;
                            n_r    <= nbyte;
                            eta3_r <= eta3;
                            bcnt   <= 6'd0;
                            state  <= S_INIT;
                        end
                S_INIT: if (sp_init_ready) state <= S_SEND;       // waits if the sponge is still mixing
                S_SEND: if (sp_in_ready) begin
                            bcnt <= bcnt + 6'd1;
                            if (bcnt == 6'd32) state <= S_FIN;
                        end
                S_FIN:  if (sp_in_ready) state <= S_RUN;
                S_RUN:  if (c_done) state <= S_IDLE;
                default: state <= S_IDLE;
            endcase
        end
    end
endmodule
// decaps_check.v  -  keeps the received ciphertext c and does the two checks of Decaps
//
//   1. k_bar = J( z || c ) = SHAKE256, 32 bytes   (the "false key" for a wrong ciphertext)
//   2. match = 1 only if the re-encrypted c' is byte for byte equal to c
//
// Use:  pulse clear; store c with c_valid / c_data (1 .. 2048 bytes).
//       put z, pulse go_j, wait until busy = 0  ->  k_bar.
//       send c' with cmp_valid / cmp_data (no wait signal); 2 clocks after the last byte
//       match is valid.
// The compare never stops early: all bytes are always looked at (constant time).
// z, k_bar: BYTE 0 AT THE TOP.  While idle all sp_ control outputs are 0.
module decaps_check (
    input  wire         clk,
    input  wire         rst_n,
    input  wire         clear,
    input  wire         c_valid,
    input  wire [7:0]   c_data,
    input  wire         go_j,
    input  wire [255:0] z,
    output reg  [255:0] k_bar,
    output wire         busy,
    input  wire         cmp_valid,
    input  wire [7:0]   cmp_data,
    output wire         match,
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
    localparam [2:0] S_IDLE = 3'd0, S_INIT = 3'd1, S_Z = 3'd2, S_C = 3'd3,
                     S_FIN  = 3'd4, S_READ = 3'd5;

    reg [2:0]   state;
    reg [11:0]  len;                    // bytes of c stored
    reg [11:0]  cidx;                   // bytes of c' compared
    reg [10:0]  raddr;                  // read address for the hash
    reg [4:0]   bcnt;                   // byte counter for z and for k_bar
    reg [255:0] z_r;

    // ---------------- the buffer (one block RAM) ----------------
    (* ram_style = "block" *) reg [7:0] mem [0:2047];
    reg  [7:0]  q;
    wire        take      = (state == S_C) && sp_in_ready;
    wire [10:0] raddr_nxt = take ? raddr + 11'd1 : raddr;

    always @(posedge clk) begin
        if (c_valid) mem[len[10:0]] <= c_data;
        q <= mem[cmp_valid ? cidx[10:0] : raddr_nxt];
    end

    // ---------------- compare: the stored byte arrives one clock later ----------------
    reg       v1;
    reg [7:0] byte1;
    reg       over;                     // c' is longer than c
    reg [7:0] diff;                     // collects every differing bit

    always @(posedge clk) begin
        v1    <= rst_n && !clear && cmp_valid;
        byte1 <= cmp_data;
        if (!rst_n || clear) begin
            cidx <= 12'd0;
            diff <= 8'd0;
            over <= 1'b0;
        end else begin
            if (cmp_valid) begin
                cidx <= cidx + 12'd1;
                if (cidx >= len) over <= 1'b1;
            end
            if (v1) diff <= diff | (q ^ byte1);
        end
    end

    assign match = (diff == 8'd0) && !over && (cidx == len) && (len != 12'd0);

    // ---------------- J( z || c ) ----------------
    wire [7:0] sh = {(5'd31 - bcnt), 3'b000};

    assign sp_init      = (state == S_INIT) && sp_init_ready;
    assign sp_mode      = 2'd3;                                   // SHAKE256
    assign sp_in_valid  = (state == S_Z) || (state == S_C);
    assign sp_in_data   = (state == S_C) ? q : z_r[sh +: 8];
    assign sp_in_fin    = (state == S_FIN) && sp_in_ready;
    assign sp_out_ready = (state == S_READ);
    assign busy         = (state != S_IDLE);

    always @(posedge clk) begin
        if (!rst_n) begin
            state <= S_IDLE;
            len   <= 12'd0;
            raddr <= 11'd0;
            bcnt  <= 5'd0;
            k_bar <= 256'd0;
        end else begin
            if (clear)        len <= 12'd0;
            else if (c_valid) len <= len + 12'd1;

            case (state)
                S_IDLE: if (go_j) begin
                            z_r   <= z;
                            raddr <= 11'd0;
                            bcnt  <= 5'd0;
                            state <= S_INIT;
                        end
                S_INIT: if (sp_init_ready) state <= S_Z;
                S_Z:    if (sp_in_ready) begin
                            bcnt <= bcnt + 5'd1;                  // wraps to 0 after 31
                            if (bcnt == 5'd31) state <= S_C;
                        end
                S_C:    if (sp_in_ready) begin
                            raddr <= raddr_nxt;
                            if ({1'b0, raddr} == len - 12'd1) state <= S_FIN;
                        end
                S_FIN:  if (sp_in_ready) state <= S_READ;
                S_READ: if (sp_out_valid) begin
                            k_bar <= {k_bar[247:0], sp_out_data};
                            bcnt  <= bcnt + 5'd1;
                            if (bcnt == 5'd31) state <= S_IDLE;
                        end
                default: state <= S_IDLE;
            endcase
        end
    end
endmodule
// ek_hash.v  -  H(ek) = SHA3-256(ek), using the SHARED keccak_sponge
//
// keygen_out cannot wait, the sponge sometimes must.  So the bytes are first stored in a
// small block RAM, and hashed after the last byte has arrived.
//
// How to use (when busy = 0):
//   give the bytes: in_valid = 1 with in_data (gaps are allowed); in_last = 1 with the last one.
//   Then busy = 1.  When busy = 0 again, h holds the hash (BYTE 0 AT THE TOP).
// 1 .. 2048 bytes.  While idle, sp_init, sp_in_valid, sp_in_fin and sp_out_ready are all 0.
module ek_hash (
    input  wire         clk,
    input  wire         rst_n,
    input  wire         in_valid,
    input  wire [7:0]   in_data,
    input  wire         in_last,
    output reg  [255:0] h,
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
    localparam [2:0] S_LOAD = 3'd0, S_INIT = 3'd1, S_SEND = 3'd2,
                     S_FIN  = 3'd3, S_READ = 3'd4;

    reg [2:0]  state;
    reg [10:0] waddr, raddr, last_addr;
    reg [4:0]  bcnt;                        // hash byte counter 0..31

    // ---------------- the buffer (one block RAM) ----------------
    (* ram_style = "block" *) reg [7:0] mem [0:2047];
    reg  [7:0]  q;                           // always holds mem[raddr]
    wire        take      = (state == S_SEND) && sp_in_ready;
    wire [10:0] raddr_nxt = take ? raddr + 11'd1 : raddr;

    always @(posedge clk) begin
        if (state == S_LOAD && in_valid) mem[waddr] <= in_data;
        q <= mem[raddr_nxt];
    end

    assign sp_init      = (state == S_INIT) && sp_init_ready;
    assign sp_mode      = 2'd0;                                   // SHA3-256
    assign sp_in_valid  = (state == S_SEND);
    assign sp_in_data   = q;
    assign sp_in_fin    = (state == S_FIN) && sp_in_ready;
    assign sp_out_ready = (state == S_READ);
    assign busy         = (state != S_LOAD);

    always @(posedge clk) begin
        if (!rst_n) begin
            state     <= S_LOAD;
            waddr     <= 11'd0;
            raddr     <= 11'd0;
            last_addr <= 11'd0;
            bcnt      <= 5'd0;
            h         <= 256'd0;
        end else begin
            case (state)
                S_LOAD: if (in_valid) begin
                            if (in_last) begin
                                last_addr <= waddr;
                                waddr     <= 11'd0;
                                raddr     <= 11'd0;
                                state     <= S_INIT;
                            end else
                                waddr <= waddr + 11'd1;
                        end
                S_INIT: if (sp_init_ready) state <= S_SEND;
                S_SEND: if (sp_in_ready) begin
                            raddr <= raddr_nxt;
                            if (raddr == last_addr) state <= S_FIN;
                        end
                S_FIN:  if (sp_in_ready) begin
                            bcnt  <= 5'd0;
                            state <= S_READ;
                        end
                S_READ: if (sp_out_valid) begin
                            h    <= {h[247:0], sp_out_data};
                            bcnt <= bcnt + 5'd1;
                            if (bcnt == 5'd31) state <= S_LOAD;
                        end
                default: state <= S_LOAD;
            endcase
        end
    end
endmodule
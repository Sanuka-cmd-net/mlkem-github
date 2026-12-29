// poly_ntt_xfer.v  -  runs the NTT (or inverse NTT) on one polynomial of poly_mem, in place
//
// How to use (when busy = 0):
//   put the slot number on slot, inv = 0 (forward NTT) or 1 (inverse NTT incl. x 1/128),
//   pulse go for one clock; wait until busy = 0 again. About 1,470 clocks.
// The memory is NOT inside: connect read port A and the write port to poly_mem. The write
// port is only active while busy = 1. ntt_core is inside.
//
// Steps:  LOAD  : poly_mem pair -> ntt_core, one number per clock (256 clocks)
//         START : one clock pulse
//         WAIT  : until ntt_core says done
//         STORE : read ntt_core one number per clock, put two numbers together, write the pair
module poly_ntt_xfer (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        go,
    input  wire [4:0]  slot,
    input  wire        inv,
    output wire        busy,
    // poly_mem read port A
    output wire [11:0] ra_addr,
    input  wire [23:0] ra_data,
    // poly_mem write port
    output wire        we_e,
    output wire        we_o,
    output wire [11:0] w_addr,
    output wire [23:0] w_data
);
    localparam [2:0] S_IDLE = 3'd0, S_LOAD = 3'd1, S_START = 3'd2,
                     S_WAIT = 3'd3, S_STORE = 3'd4;

    reg [2:0]  state;
    reg [8:0]  n;                      // number counter, 0..256
    reg [4:0]  slot_r;
    reg        inv_r;
    reg        v1;                     // "the number issued one clock ago is valid"
    reg [7:0]  n1;                     // its index
    reg [11:0] even_r;                 // the even number waiting for its odd partner

    wire        ntt_busy, ntt_done;
    wire [11:0] rd_data;

    wire        ld_we   = v1 && (state == S_LOAD);
    wire [11:0] ld_data = n1[0] ? ra_data[23:12] : ra_data[11:0];
    wire        start   = (state == S_START);

    ntt_core u_ntt (
        .clk(clk), .rst_n(rst_n),
        .start(start), .inv(inv_r), .busy(ntt_busy), .done(ntt_done),
        .ld_we(ld_we), .ld_addr(n1), .ld_data(ld_data),
        .rd_addr(n[7:0]), .rd_data(rd_data)
    );

    always @(posedge clk) begin
        if (!rst_n) begin
            state <= S_IDLE;
            n     <= 9'd0;
            v1    <= 1'b0;
            n1    <= 8'd0;
        end else begin
            case (state)
                S_IDLE: begin
                    v1 <= 1'b0;
                    if (go) begin
                        slot_r <= slot;
                        inv_r  <= inv;
                        n      <= 9'd0;
                        state  <= S_LOAD;
                    end
                end
                S_LOAD: begin
                    v1 <= (n < 9'd256);
                    n1 <= n[7:0];
                    n  <= n + 9'd1;
                    if (n == 9'd256) state <= S_START;
                end
                S_START: begin
                    v1    <= 1'b0;
                    state <= S_WAIT;
                end
                S_WAIT: begin
                    if (ntt_done) begin
                        n     <= 9'd0;
                        state <= S_STORE;
                    end
                end
                S_STORE: begin
                    v1 <= (n < 9'd256);
                    n1 <= n[7:0];
                    n  <= n + 9'd1;
                    if (v1 && !n1[0]) even_r <= rd_data;
                    if (n == 9'd256) state <= S_IDLE;
                end
                default: state <= S_IDLE;
            endcase
        end
    end

    assign busy    = (state != S_IDLE);
    assign ra_addr = {slot_r, n[7:1]};
    assign we_e    = (state == S_STORE) && v1 && n1[0];
    assign we_o    = we_e;
    assign w_addr  = {slot_r, n1[7:1]};
    assign w_data  = {rd_data, even_r};
endmodule
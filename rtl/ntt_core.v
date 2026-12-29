// ntt_core.v  -  ML-KEM 256-point NTT / inverse NTT engine (FIPS 203 Algorithms 9 and 10)
//
// Uses the 5 blocks you already tested:
//   ntt_addr_gen (which two coefficients + which zeta), ntt_zeta_rom, ntt_bank_mem,
//   ntt_bfly (with modmul inside).
// One butterfly per clock; 7 stages x 128 butterflies.
//
// How to use:
//   1. while idle (busy = 0) write the 256 coefficients with ld_we / ld_addr / ld_data
//   2. pulse start for one clock (inv = 0 forward NTT, inv = 1 inverse NTT incl. the x 1/128)
//   3. wait for the one-clock pulse done
//   4. read results with rd_addr; rd_data is valid 1 clock after rd_addr
module ntt_core (
    input  wire        clk,
    input  wire        rst_n,

    input  wire        start,
    input  wire        inv,
    output wire        busy,
    output reg         done,

    input  wire        ld_we,
    input  wire [7:0]  ld_addr,
    input  wire [11:0] ld_data,

    input  wire [7:0]  rd_addr,
    output wire [11:0] rd_data
);
    // wait time between stages. The last write of a stage happens 8 clocks after
    // its last read address, the next stage must read after that.
    localparam integer DRAIN = 8;

    // ------------------------------------------------------------ control FSM
    localparam [1:0] S_IDLE = 2'd0, S_RUN = 2'd1, S_DRAIN = 2'd2;
    reg [1:0] state;
    reg       inv_r;
    reg [2:0] s;              // stage: butterfly distance is 2^s
    reg [6:0] p;              // butterfly number inside the stage, 0..127
    reg [3:0] dcnt;

    assign busy = (state != S_IDLE);
    wire run = (state == S_RUN);
    wire last_stage = inv_r ? (s == 3'd7) : (s == 3'd1);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= S_IDLE; done <= 1'b0; s <= 3'd7; p <= 7'd0; dcnt <= 4'd0; inv_r <= 1'b0;
        end else begin
            done <= 1'b0;
            case (state)
                S_IDLE: if (start) begin
                    inv_r <= inv;
                    s     <= inv ? 3'd1 : 3'd7;       // forward starts with distance 128
                    p     <= 7'd0;
                    state <= S_RUN;
                end
                S_RUN: begin
                    p <= p + 7'd1;
                    if (p == 7'd127) begin
                        state <= S_DRAIN;
                        dcnt  <= 4'd0;
                    end
                end
                S_DRAIN: begin
                    dcnt <= dcnt + 4'd1;
                    if (dcnt == DRAIN - 1) begin
                        if (last_stage) begin
                            state <= S_IDLE;
                            done  <= 1'b1;
                        end else begin
                            s     <= inv_r ? (s + 3'd1) : (s - 3'd1);
                            p     <= 7'd0;
                            state <= S_RUN;
                        end
                    end
                end
                default: state <= S_IDLE;
            endcase
        end
    end

    // ------------------------------------------- which coefficients, which zeta
    wire [7:0] addr_a, addr_b;
    wire [6:0] zidx;
    wire       scale;
    ntt_addr_gen u_addr (.inv(inv_r), .s(s), .p(p),
                         .addr_a(addr_a), .addr_b(addr_b), .zidx(zidx), .scale(scale));

    wire [11:0] zeta;                                  // 1 clock after zidx
    ntt_zeta_rom u_rom (.clk(clk), .idx(zidx), .z(zeta));

    // --------------------------------------------------------------- memory
    wire [11:0] a_data, b_data;                        // 1 clock after addr_a / addr_b
    wire        w_en;
    wire [7:0]  w_a_addr, w_b_addr;
    wire [11:0] w_a_data, w_b_data;

    ntt_bank_mem u_mem (
        .clk(clk),
        .rd_a_addr(addr_a), .rd_b_addr(addr_b), .a_data(a_data), .b_data(b_data),
        .w_en(w_en), .w_a_addr(w_a_addr), .w_b_addr(w_b_addr),
        .w_a_data(w_a_data), .w_b_data(w_b_data),
        .ext_sel(~busy), .ext_we(ld_we), .ext_addr(busy ? 8'd0 : (ld_we ? ld_addr : rd_addr)),
        .ext_wdata(ld_data), .ext_rdata(rd_data));

    // --------------------------------------- remember what belongs to each butterfly
    // (the memory and the zeta ROM answer 1 clock later, the butterfly needs 6 more)
    reg        r_inv, r_scale;
    reg [7:0]  r_aa, r_ab;
    always @(posedge clk) begin
        r_inv   <= inv_r;
        r_scale <= scale;
        r_aa    <= addr_a;
        r_ab    <= addr_b;
    end

    reg [6:0] v_sh;                                    // "this slot holds a real butterfly"
    reg [7:0] aa_sh [0:5];
    reg [7:0] ab_sh [0:5];
    integer k;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) v_sh <= 7'd0;
        else        v_sh <= {v_sh[5:0], run};
    end
    // v_sh[0] lines up with r_aa / r_ab; aa_sh[0] is one clock later
    always @(posedge clk) begin
        aa_sh[0] <= r_aa;
        ab_sh[0] <= r_ab;
        for (k = 1; k < 6; k = k + 1) begin
            aa_sh[k] <= aa_sh[k-1];
            ab_sh[k] <= ab_sh[k-1];
        end
    end

    // --------------------------------------------------------------- butterfly
    wire [11:0] a_out, b_out;
    ntt_bfly u_bfly (.clk(clk), .inv(r_inv), .scale(r_scale),
                     .a(a_data), .b(b_data), .zeta(zeta),
                     .a_out(a_out), .b_out(b_out));

    assign w_en     = v_sh[6];
    assign w_a_addr = aa_sh[5];
    assign w_b_addr = ab_sh[5];
    assign w_a_data = a_out;
    assign w_b_data = b_out;
endmodule
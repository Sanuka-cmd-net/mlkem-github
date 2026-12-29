// keccak_sponge.v  -  SHA3-256, SHA3-512, SHAKE128, SHAKE256 (byte by byte)
//
// mode : 0 = SHA3-256 (rate 136)   1 = SHA3-512 (rate 72)
//        2 = SHAKE128 (rate 168)   3 = SHAKE256 (rate 136)
//
// How to use:
//   1. wait until init_ready = 1, then pulse init for one clock with the mode
//   2. send the message bytes: set in_valid = 1 and in_data; a byte is taken on every
//      clock where in_ready = 1 (in_ready drops while a block is being mixed)
//   3. when the message is finished (also for an empty message) pulse in_fin
//      while in_ready = 1
//   4. read the answer: out_valid = 1 shows a byte on out_data, it is taken on every
//      clock where out_ready = 1.  SHAKE can give as many bytes as you want.
// Inside it uses keccak_f (tested) and a 1600-bit state register.
module keccak_sponge (
    input  wire        clk,
    input  wire        rst_n,

    input  wire        init,
    input  wire [1:0]  mode,
    output wire        init_ready,

    input  wire        in_valid,
    input  wire [7:0]  in_data,
    input  wire        in_fin,
    output wire        in_ready,

    output wire        out_valid,
    output wire [7:0]  out_data,
    input  wire        out_ready
);
    localparam [2:0] S_IDLE = 3'd0, S_ABSORB = 3'd1, S_PAD = 3'd2,
                     S_KSTART = 3'd3, S_KWAIT = 3'd4, S_SQUEEZE = 3'd5;

    reg  [2:0]    state;
    reg  [1:0]    mode_r;
    reg  [7:0]    pos;               // byte position inside the current block
    reg           to_squeeze;        // after the permutation: 0 = back to absorbing, 1 = squeezing
    reg  [1599:0] sp_st;             // the sponge state

    // rate (block size in bytes) and padding byte for the chosen mode
    wire [7:0] rate   = (mode_r == 2'd0) ? 8'd136 :
                        (mode_r == 2'd1) ? 8'd72  :
                        (mode_r == 2'd2) ? 8'd168 : 8'd136;
    wire [7:0] suffix = mode_r[1] ? 8'h1F : 8'h06;

    // the permutation engine
    wire          kf_start = (state == S_KSTART);
    wire          kf_busy, kf_done;
    wire [1599:0] kf_out;
    keccak_f u_kf (.clk(clk), .rst_n(rst_n), .start(kf_start), .state_in(sp_st),
                   .busy(kf_busy), .done(kf_done), .state_out(kf_out));

    // absorbing one byte: XOR it into byte number pos of the state
    wire [1599:0] abs_st = sp_st ^ ({1592'd0, in_data} << (8 * pos));
    // padding: suffix byte at pos, and 0x80 at the last byte of the block
    wire [1599:0] pad_st = sp_st ^ ({1592'd0, suffix} << (8 * pos))
                                 ^ ({1592'd0, 8'h80}  << (8 * (rate - 8'd1)));

    assign in_ready   = (state == S_ABSORB);
    assign out_valid  = (state == S_SQUEEZE);
    assign out_data   = sp_st[8 * pos +: 8];
    assign init_ready = (state == S_IDLE) || (state == S_ABSORB) || (state == S_SQUEEZE);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state      <= S_IDLE;
            mode_r     <= 2'd0;
            pos        <= 8'd0;
            to_squeeze <= 1'b0;
            sp_st      <= 1600'd0;
        end else if (init && init_ready) begin
            state      <= S_ABSORB;
            mode_r     <= mode;
            pos        <= 8'd0;
            to_squeeze <= 1'b0;
            sp_st      <= 1600'd0;
        end else begin
            case (state)
                S_ABSORB: begin
                    if (in_fin) begin
                        state <= S_PAD;
                    end else if (in_valid) begin
                        sp_st <= abs_st;
                        if (pos == rate - 8'd1) begin        // block is full: mix it
                            pos        <= 8'd0;
                            to_squeeze <= 1'b0;
                            state      <= S_KSTART;
                        end else begin
                            pos <= pos + 8'd1;
                        end
                    end
                end
                S_PAD: begin
                    sp_st      <= pad_st;
                    to_squeeze <= 1'b1;
                    state      <= S_KSTART;
                end
                S_KSTART: begin
                    state <= S_KWAIT;
                end
                S_KWAIT: begin
                    if (kf_done) begin
                        sp_st <= kf_out;
                        pos   <= 8'd0;
                        state <= to_squeeze ? S_SQUEEZE : S_ABSORB;
                    end
                end
                S_SQUEEZE: begin
                    if (out_ready) begin
                        if (pos == rate - 8'd1) begin        // all bytes of this block given: mix again
                            pos        <= 8'd0;
                            to_squeeze <= 1'b1;
                            state      <= S_KSTART;
                        end else begin
                            pos <= pos + 8'd1;
                        end
                    end
                end
                default: state <= S_IDLE;
            endcase
        end
    end
endmodule
// keccak_f.v  -  the full Keccak-f[1600] permutation (24 rounds), one round per clock
//
// How to use:
//   1. put the 1600-bit state on state_in and pulse start for one clock (while busy = 0)
//   2. busy = 1 while the 24 rounds run
//   3. done is a one-clock pulse when the result is ready; state_out then holds it
//      (state_out stays unchanged until the next start)
// Uses keccak_round (already tested) once and loops it 24 times.
module keccak_f (
    input  wire          clk,
    input  wire          rst_n,
    input  wire          start,
    input  wire [1599:0] state_in,
    output reg           busy,
    output reg           done,
    output wire [1599:0] state_out
);
    reg  [1599:0] st;               // the state that is being mixed
    reg  [4:0]    rnd;              // round number 0..23
    wire [1599:0] st_next;
    reg  [63:0]   rc_cur;

    // the 24 round constants
    always @(*) begin
        case (rnd)
            5'd0: rc_cur = 64'h0000000000000001;
            5'd1: rc_cur = 64'h0000000000008082;
            5'd2: rc_cur = 64'h800000000000808A;
            5'd3: rc_cur = 64'h8000000080008000;
            5'd4: rc_cur = 64'h000000000000808B;
            5'd5: rc_cur = 64'h0000000080000001;
            5'd6: rc_cur = 64'h8000000080008081;
            5'd7: rc_cur = 64'h8000000000008009;
            5'd8: rc_cur = 64'h000000000000008A;
            5'd9: rc_cur = 64'h0000000000000088;
            5'd10: rc_cur = 64'h0000000080008009;
            5'd11: rc_cur = 64'h000000008000000A;
            5'd12: rc_cur = 64'h000000008000808B;
            5'd13: rc_cur = 64'h800000000000008B;
            5'd14: rc_cur = 64'h8000000000008089;
            5'd15: rc_cur = 64'h8000000000008003;
            5'd16: rc_cur = 64'h8000000000008002;
            5'd17: rc_cur = 64'h8000000000000080;
            5'd18: rc_cur = 64'h000000000000800A;
            5'd19: rc_cur = 64'h800000008000000A;
            5'd20: rc_cur = 64'h8000000080008081;
            5'd21: rc_cur = 64'h8000000000008080;
            5'd22: rc_cur = 64'h0000000080000001;
            5'd23: rc_cur = 64'h8000000080008008;
            default: rc_cur = 64'h0000000000000000;
        endcase
    end

    keccak_round u_round (.state_in(st), .rc(rc_cur), .state_out(st_next));

    assign state_out = st;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            busy <= 1'b0;
            done <= 1'b0;
            rnd  <= 5'd0;
        end else begin
            done <= 1'b0;
            if (!busy) begin
                if (start) begin
                    busy <= 1'b1;
                    rnd  <= 5'd0;
                end
            end else begin
                if (rnd == 5'd23) begin
                    busy <= 1'b0;
                    done <= 1'b1;
                end else begin
                    rnd <= rnd + 5'd1;
                end
            end
        end
    end

    // the state register: load at start, then take one round per clock
    always @(posedge clk) begin
        if (!busy && start)
            st <= state_in;
        else if (busy)
            st <= st_next;
    end
endmodule
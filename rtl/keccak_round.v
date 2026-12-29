// keccak_round.v  -  ONE round of Keccak-f[1600] (theta, rho, pi, chi, iota)
// Purely combinational: no clock.  state_out is the answer for state_in and rc.
//
// The 1600-bit state is 25 lanes of 64 bits.  Lane i = x + 5*y sits at bits [64*i +: 64].
// (this is the same byte order as the 200-byte state in keccak_ref.py)
module keccak_round (
    input  wire [1599:0] state_in,
    input  wire [63:0]   rc,            // round constant of this round
    output wire [1599:0] state_out
);
    // how far each lane is rotated in the rho step (6 bits per lane, lane 24 first)
    localparam [149:0] RHO = {6'd14, 6'd56, 6'd61, 6'd2,  6'd18,
                              6'd8,  6'd21, 6'd15, 6'd45, 6'd41,
                              6'd39, 6'd25, 6'd43, 6'd10, 6'd3,
                              6'd20, 6'd55, 6'd6,  6'd44, 6'd36,
                              6'd27, 6'd28, 6'd62, 6'd1,  6'd0};

    wire [63:0] a  [0:24];              // input lanes
    wire [63:0] c  [0:4];               // theta: column parities
    wire [63:0] d  [0:4];               // theta: values to mix in
    wire [63:0] t  [0:24];              // after theta
    wire [63:0] b  [0:24];              // after rho and pi
    wire [63:0] o  [0:24];              // after chi

    genvar x, y, i;
    generate
        for (i = 0; i < 25; i = i + 1) begin : g_in
            assign a[i] = state_in[64*i +: 64];
        end

        // ---- theta ----
        for (x = 0; x < 5; x = x + 1) begin : g_theta_c
            assign c[x] = a[x] ^ a[x + 5] ^ a[x + 10] ^ a[x + 15] ^ a[x + 20];
        end
        for (x = 0; x < 5; x = x + 1) begin : g_theta_d
            assign d[x] = c[(x + 4) % 5] ^ {c[(x + 1) % 5][62:0], c[(x + 1) % 5][63]};
        end
        for (i = 0; i < 25; i = i + 1) begin : g_theta
            assign t[i] = a[i] ^ d[i % 5];
        end

        // ---- rho (rotate each lane) and pi (move it to a new place) ----
        for (x = 0; x < 5; x = x + 1) begin : g_rp_x
            for (y = 0; y < 5; y = y + 1) begin : g_rp_y
                localparam integer N = RHO[6*(x + 5*y) +: 6];
                if (N == 0) begin : g_rot0
                    assign b[y + 5*((2*x + 3*y) % 5)] = t[x + 5*y];
                end else begin : g_rot
                    assign b[y + 5*((2*x + 3*y) % 5)] =
                        (t[x + 5*y] << N) | (t[x + 5*y] >> (64 - N));
                end
            end
        end

        // ---- chi ----
        for (x = 0; x < 5; x = x + 1) begin : g_chi_x
            for (y = 0; y < 5; y = y + 1) begin : g_chi_y
                assign o[x + 5*y] = b[x + 5*y] ^ (~b[((x + 1) % 5) + 5*y] & b[((x + 2) % 5) + 5*y]);
            end
        end

        // ---- iota (only lane 0 gets the round constant) and output ----
        assign state_out[63:0] = o[0] ^ rc;
        for (i = 1; i < 25; i = i + 1) begin : g_out
            assign state_out[64*i +: 64] = o[i];
        end
    endgenerate
endmodule
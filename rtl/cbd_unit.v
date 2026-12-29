// cbd_unit.v  -  SamplePolyCBD (FIPS 203 Algorithm 8): makes the small "noise" numbers
//
//   eta = 2 : 4 bits give one number   x = bit0 + bit1,        y = bit2 + bit3
//   eta = 3 : 6 bits give one number   x = bit0 + bit1 + bit2, y = bit3 + bit4 + bit5
//   number = x - y  (between -eta and +eta), stored mod 3329 (a negative d becomes 3329 + d)
// Bits are taken from the bytes starting with the lowest bit of each byte.
// 256 numbers need 128 bytes (eta 2) or 192 bytes (eta 3) of input.
//
// How to use:
//   1. set eta3 (0 = eta 2, 1 = eta 3) and pulse start for one clock
//   2. give bytes: in_valid = 1 with in_data; a byte is taken on every clock where in_ready = 1
//   3. every number comes out on out_data when out_valid = 1; it is taken on every clock
//      where out_ready = 1.  out_idx tells which of the 256 numbers it is.
//   4. done = 1 after the 256th number was taken
module cbd_unit (
    input  wire        clk,
    input  wire        rst_n,

    input  wire        start,
    input  wire        eta3,

    input  wire        in_valid,
    input  wire [7:0]  in_data,
    output wire        in_ready,

    output wire        out_valid,
    output wire [11:0] out_data,
    output wire [7:0]  out_idx,
    input  wire        out_ready,

    output wire        done
);
    localparam [1:0] S_IDLE = 2'd0, S_COLLECT = 2'd1, S_EMIT = 2'd2, S_DONE = 2'd3;
    localparam [11:0] Q = 12'd3329;

    reg [1:0]  state;
    reg        eta3_r;
    reg [1:0]  cnt;                    // bytes collected so far in this group
    reg [23:0] acc;                    // the bits of the group (little-endian)
    reg [1:0]  e;                      // which number of the group is shown now
    reg [8:0]  nout;                   // how many numbers were taken so far (0..256)

    // the 4 (or 6) bits of the number that is shown now
    wire [5:0] bits = eta3_r ? (acc >> (6 * e)) : (acc >> (4 * e));
    wire [2:0] x    = eta3_r ? ({2'b00, bits[0]} + {2'b00, bits[1]} + {2'b00, bits[2]})
                             : ({2'b00, bits[0]} + {2'b00, bits[1]});
    wire [2:0] y    = eta3_r ? ({2'b00, bits[3]} + {2'b00, bits[4]} + {2'b00, bits[5]})
                             : ({2'b00, bits[2]} + {2'b00, bits[3]});
    wire [3:0] diff = {1'b0, x} - {1'b0, y};                    // -3..+3 as a 4-bit signed number
    wire [11:0] coef = diff[3] ? (Q + {8'hFF, diff}) : {8'd0, diff};   // negative: add 3329

    wire [1:0] last_e = eta3_r ? 2'd3 : 2'd1;                    // numbers per group minus 1
    wire [1:0] last_c = eta3_r ? 2'd2 : 2'd0;                    // bytes per group minus 1

    assign in_ready  = (state == S_COLLECT);
    assign out_valid = (state == S_EMIT);
    assign out_data  = coef;
    assign out_idx   = nout[7:0];
    assign done      = (state == S_DONE);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state  <= S_IDLE;
            eta3_r <= 1'b0;
            cnt    <= 2'd0;
            acc    <= 24'd0;
            e      <= 2'd0;
            nout   <= 9'd0;
        end else begin
            case (state)
                S_IDLE, S_DONE: begin
                    if (start) begin
                        state  <= S_COLLECT;
                        eta3_r <= eta3;
                        cnt    <= 2'd0;
                        nout   <= 9'd0;
                    end
                end
                S_COLLECT: begin
                    if (in_valid) begin
                        case (cnt)
                            2'd0:    acc[7:0]   <= in_data;
                            2'd1:    acc[15:8]  <= in_data;
                            default: acc[23:16] <= in_data;
                        endcase
                        if (cnt == last_c) begin
                            cnt   <= 2'd0;
                            e     <= 2'd0;
                            state <= S_EMIT;
                        end else begin
                            cnt <= cnt + 2'd1;
                        end
                    end
                end
                S_EMIT: begin
                    if (out_ready) begin
                        nout <= nout + 9'd1;
                        if (nout == 9'd255) begin
                            state <= S_DONE;
                        end else if (e == last_e) begin
                            state <= S_COLLECT;
                        end else begin
                            e <= e + 2'd1;
                        end
                    end
                end
                default: state <= S_IDLE;
            endcase
        end
    end
endmodule
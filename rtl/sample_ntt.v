// sample_ntt.v  -  SampleNTT (FIPS 203 Algorithm 7): the "rejection sampler"
//
// It reads random bytes (from the SHAKE128 hash), 3 bytes at a time:
//     d1 = byte0 + 256 * (byte1 mod 16)         d2 = (byte1 / 16) + 16 * byte2
// and keeps every candidate that is smaller than 3329.  It stops after 256 numbers.
//
// How to use:
//   1. pulse start for one clock
//   2. give bytes: in_valid = 1 with in_data; a byte is taken on every clock where in_ready = 1
//   3. every number comes out on out_data when out_valid = 1; it is taken on every clock
//      where out_ready = 1.  out_idx tells which of the 256 numbers it is.
//   4. done = 1 after the 256th number was taken (in_ready is then 0 and no more bytes are used)
module sample_ntt (
    input  wire        clk,
    input  wire        rst_n,

    input  wire        start,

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
    reg [1:0]  cnt;                    // which of the 3 bytes we are waiting for
    reg [7:0]  b0, b1, b2;
    reg        which;                  // 0 = looking at d1, 1 = looking at d2
    reg [8:0]  nacc;                   // how many numbers were taken so far (0..256)

    wire [11:0] d1  = {b1[3:0], b0};                 // byte0 + 256*(byte1 mod 16)
    wire [11:0] d2  = {b2, b1[7:4]};                 // byte1/16 + 16*byte2
    wire [11:0] cand = which ? d2 : d1;
    wire        good = (cand < Q);

    assign in_ready  = (state == S_COLLECT);
    assign out_valid = (state == S_EMIT) && good;
    assign out_data  = cand;
    assign out_idx   = nacc[7:0];
    assign done      = (state == S_DONE);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= S_IDLE;
            cnt   <= 2'd0;
            which <= 1'b0;
            nacc  <= 9'd0;
            b0 <= 8'd0; b1 <= 8'd0; b2 <= 8'd0;
        end else begin
            case (state)
                S_IDLE, S_DONE: begin
                    if (start) begin
                        state <= S_COLLECT;
                        cnt   <= 2'd0;
                        which <= 1'b0;
                        nacc  <= 9'd0;
                    end
                end
                S_COLLECT: begin
                    if (in_valid) begin
                        case (cnt)
                            2'd0: b0 <= in_data;
                            2'd1: b1 <= in_data;
                            default: b2 <= in_data;
                        endcase
                        if (cnt == 2'd2) begin
                            cnt   <= 2'd0;
                            which <= 1'b0;
                            state <= S_EMIT;
                        end else begin
                            cnt <= cnt + 2'd1;
                        end
                    end
                end
                S_EMIT: begin
                    if (!good || out_ready) begin       // a rejected candidate is skipped at once
                        if (good) nacc <= nacc + 9'd1;
                        if (good && nacc == 9'd255) begin
                            state <= S_DONE;            // that was the 256th number
                        end else if (which) begin
                            state <= S_COLLECT;         // both candidates handled: next 3 bytes
                        end else begin
                            which <= 1'b1;
                        end
                    end
                end
                default: state <= S_IDLE;
            endcase
        end
    end
endmodule
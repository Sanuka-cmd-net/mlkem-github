// ntt_bank_mem.v  -  the coefficient memory of the NTT: two banks of 128 numbers
//
// The 256 coefficients live in two banks.  A coefficient with address A is in
//     bank = parity of the bits of A (^A),   place inside the bank = A[7:1]
// The two numbers of one butterfly are always in different banks, so both can
// be read (and written) in the SAME clock.
//
// Three ports:
//   butterfly read  : give rd_a_addr and rd_b_addr -> a_data and b_data appear 1 clock later
//   butterfly write : w_en with w_a_addr, w_b_addr and the two new numbers (one clock)
//   outside port    : ext_sel = 1 gives the memory to the outside world
//                     (ext_we/ext_addr/ext_wdata to write, ext_rdata is the answer 1 clock later)
// While ext_sel = 1 the butterfly write port is ignored.
// Reading an address in the same clock it is written gives the OLD value.
module ntt_bank_mem (
    input  wire        clk,

    input  wire [7:0]  rd_a_addr,
    input  wire [7:0]  rd_b_addr,
    output wire [11:0] a_data,
    output wire [11:0] b_data,

    input  wire        w_en,
    input  wire [7:0]  w_a_addr,
    input  wire [7:0]  w_b_addr,
    input  wire [11:0] w_a_data,
    input  wire [11:0] w_b_data,

    input  wire        ext_sel,
    input  wire        ext_we,
    input  wire [7:0]  ext_addr,
    input  wire [11:0] ext_wdata,
    output wire [11:0] ext_rdata
);
    reg [11:0] mem0 [0:127];
    reg [11:0] mem1 [0:127];
    reg [11:0] q0, q1;

    wire bank_ra = ^rd_a_addr;               // bank of operand a (read)
    wire bank_wa = ^w_a_addr;                // bank of operand a (write)
    wire bank_ea = ^ext_addr;                // bank of the outside address

    // ---- read addresses of the two banks ----
    wire [6:0] ra0 = ext_sel ? ext_addr[7:1] : (bank_ra ? rd_b_addr[7:1] : rd_a_addr[7:1]);
    wire [6:0] ra1 = ext_sel ? ext_addr[7:1] : (bank_ra ? rd_a_addr[7:1] : rd_b_addr[7:1]);

    // ---- write side of the two banks ----
    wire        bw_en = w_en & ~ext_sel;
    wire        we0   = ext_sel ? (ext_we & ~bank_ea) : bw_en;
    wire        we1   = ext_sel ? (ext_we &  bank_ea) : bw_en;
    wire [6:0]  wa0   = ext_sel ? ext_addr[7:1] : (bank_wa ? w_b_addr[7:1] : w_a_addr[7:1]);
    wire [6:0]  wa1   = ext_sel ? ext_addr[7:1] : (bank_wa ? w_a_addr[7:1] : w_b_addr[7:1]);
    wire [11:0] wd0   = ext_sel ? ext_wdata : (bank_wa ? w_b_data : w_a_data);
    wire [11:0] wd1   = ext_sel ? ext_wdata : (bank_wa ? w_a_data : w_b_data);

    always @(posedge clk) begin
        if (we0) mem0[wa0] <= wd0;
        q0 <= mem0[ra0];
    end
    always @(posedge clk) begin
        if (we1) mem1[wa1] <= wd1;
        q1 <= mem1[ra1];
    end

    // remember which bank held what, until the data comes out
    reg r_bank_ra, r_bank_ea;
    always @(posedge clk) begin
        r_bank_ra <= bank_ra;
        r_bank_ea <= bank_ea;
    end

    assign a_data    = r_bank_ra ? q1 : q0;
    assign b_data    = r_bank_ra ? q0 : q1;
    assign ext_rdata = r_bank_ea ? q1 : q0;
endmodule
// poly_mem.v  -  main polynomial store of the ML-KEM core
//
// NSLOT polynomials (max 32), each 128 "pairs"; a pair = 2 numbers of 12 bits = 24 bits:
//     pair = { odd number [23:12], even number [11:0] }
// Address (12 bits) = { slot[4:0], pair[6:0] } = slot*128 + pair.
//
// WRITE (1 port):  we_e writes the even half, we_o writes the odd half (one or both).
// READ  (3 ports A, B, C, each with its own address): the data appears 1 clock after the address.
// If a write and a read hit the same address in the same clock, the read gives the OLD value.
//
// Each read port has its own copy of the memory (the six pm_ram12 below), all written together.

module pm_ram12 #(parameter DEPTH = 4096) (
    input  wire        clk,
    input  wire        we,
    input  wire [11:0] waddr,
    input  wire [11:0] wdata,
    input  wire [11:0] raddr,
    output reg  [11:0] rdata
);
    reg [11:0] mem [0:DEPTH-1];
    always @(posedge clk) begin
        if (we) mem[waddr] <= wdata;
        rdata <= mem[raddr];                 // old value when waddr == raddr
    end
endmodule


module poly_mem #(parameter NSLOT = 32) (
    input  wire        clk,
    // write port
    input  wire        we_e,
    input  wire        we_o,
    input  wire [11:0] w_addr,
    input  wire [23:0] w_data,
    // read ports
    input  wire [11:0] ra_addr,
    input  wire [11:0] rb_addr,
    input  wire [11:0] rc_addr,
    output wire [23:0] ra_data,
    output wire [23:0] rb_data,
    output wire [23:0] rc_data
);
    localparam DEPTH = NSLOT * 128;

    pm_ram12 #(DEPTH) a_even (.clk(clk), .we(we_e), .waddr(w_addr), .wdata(w_data[11:0]),
                              .raddr(ra_addr), .rdata(ra_data[11:0]));
    pm_ram12 #(DEPTH) a_odd  (.clk(clk), .we(we_o), .waddr(w_addr), .wdata(w_data[23:12]),
                              .raddr(ra_addr), .rdata(ra_data[23:12]));

    pm_ram12 #(DEPTH) b_even (.clk(clk), .we(we_e), .waddr(w_addr), .wdata(w_data[11:0]),
                              .raddr(rb_addr), .rdata(rb_data[11:0]));
    pm_ram12 #(DEPTH) b_odd  (.clk(clk), .we(we_o), .waddr(w_addr), .wdata(w_data[23:12]),
                              .raddr(rb_addr), .rdata(rb_data[23:12]));

    pm_ram12 #(DEPTH) c_even (.clk(clk), .we(we_e), .waddr(w_addr), .wdata(w_data[11:0]),
                              .raddr(rc_addr), .rdata(rc_data[11:0]));
    pm_ram12 #(DEPTH) c_odd  (.clk(clk), .we(we_o), .waddr(w_addr), .wdata(w_data[23:12]),
                              .raddr(rc_addr), .rdata(rc_data[23:12]));
endmodule
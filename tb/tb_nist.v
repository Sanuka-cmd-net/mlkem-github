// tb_nist.v  -  the official NIST (ACVP, FIPS 203) test vectors, run on the mlkem core itself
// Make golden\nist.mem first:   py tests\export_acvp_hw.py
// !!! Change the file path below if your golden folder is somewhere else.
`timescale 1ns/1ps
module tb_nist;
    reg clk = 1'b0;
    always #5 clk = ~clk;

    reg          rst_n = 0, go = 0, din_valid = 0;
    reg  [1:0]   op = 0;
    reg  [7:0]   k = 0, din_data = 0;
    reg  [255:0] d = 0, z = 0, m = 0;
    wire         busy, din_ready, out_valid, out_is_ek, out_last, ek_bad, dk_bad;
    wire [7:0]   out_data;
    wire [255:0] key_k;

    mlkem dut (
        .clk(clk), .rst_n(rst_n), .go(go), .op(op), .k(k), .d(d), .z(z), .m(m), .busy(busy),
        .din_valid(din_valid), .din_data(din_data), .din_ready(din_ready),
        .out_valid(out_valid), .out_data(out_data), .out_is_ek(out_is_ek), .out_last(out_last),
        .key_k(key_k), .ek_bad(ek_bad), .dk_bad(dk_bad));

    reg [7:0] mem [0:(1<<20)-1];

    integer p, i, n, cyc, in_len, out_len, out_at, nc, wrong, lasts;
    integer test = 0, fails = 0;
    integer total [0:4], passed [0:4];          // 0 KeyGen 1 Encaps 2 Decaps 3 ek check 4 dk check
    integer kind;
    reg [7:0]   flags;
    reg [255:0] want_key;
    reg         bad_seen;

    // compare the output bytes with the expected ones
    always @(posedge clk) if (out_valid) begin
        if (nc >= out_len || out_data !== mem[out_at + nc]) wrong = wrong + 1;
        if (out_last) lasts = lasts + 1;
        nc = nc + 1;
    end

    task word(output [255:0] w);
        integer j;
        begin
            for (j = 0; j < 32; j = j + 1) w[255 - 8*j -: 8] = mem[p + j];
            p = p + 32;
        end
    endtask

    initial begin
        $readmemh("C:/work/mlkem/golden/nist.mem", mem);
        for (i = 0; i < 5; i = i + 1) begin total[i] = 0; passed[i] = 0; end
        repeat (3) @(negedge clk);
        rst_n = 1;
        p = 0;
        while (mem[p] !== 8'hFF && ^mem[p] !== 1'bx) begin
            op = mem[p]; k = mem[p+1]; flags = mem[p+2]; p = p + 3;
            word(d); word(z); word(m); word(want_key);
            in_len  = {mem[p],   mem[p+1]};
            out_len = {mem[p+2], mem[p+3]};
            p = p + 4;
            out_at = p + in_len;
            nc = 0; wrong = 0; lasts = 0; cyc = 0;

            @(negedge clk); go = 1;
            @(negedge clk); go = 0;
            for (n = 0; n < in_len; n = n + 1) begin
                din_valid = 1; din_data = mem[p + n];
                while (!din_ready && cyc < 500000) begin @(negedge clk); cyc = cyc + 1; end
                @(negedge clk); cyc = cyc + 1;
            end
            din_valid = 0;
            while (busy && cyc < 500000) begin @(negedge clk); cyc = cyc + 1; end

            kind     = flags[0] ? ((op == 1) ? 3 : 4) : op;
            bad_seen = (op == 1) ? ek_bad : (op == 2) ? dk_bad : 1'b0;
            total[kind] = total[kind] + 1;
            if (cyc < 500000 && bad_seen === flags[1] &&
                    (flags[0] || (wrong == 0 && nc == out_len && (op == 2 || op == 1 || lasts == 1)
                                  && (op == 0 || key_k === want_key))))
                passed[kind] = passed[kind] + 1;
            else begin
                fails = fails + 1;
                if (fails <= 10)
                    $display("FAIL test %0d: op=%0d k=%0d flags=%0d wrong=%0d bytes=%0d bad=%b clocks=%0d",
                             test, op, k, flags, wrong, nc, bad_seen, cyc);
            end

            test = test + 1;
            if (test % 20 == 0) $display("... %0d tests done, %0d failed", test, fails);
            p = out_at + out_len;
        end

        $display("KeyGen    %0d / %0d", passed[0], total[0]);
        $display("Encaps    %0d / %0d", passed[1], total[1]);
        $display("Decaps    %0d / %0d", passed[2], total[2]);
        $display("ek check  %0d / %0d", passed[3], total[3]);
        $display("dk check  %0d / %0d", passed[4], total[4]);
        if (fails == 0 && test > 0) $display("ALL PASS - %0d NIST vectors on the hardware core", test);
        else                        $display("FAIL: %0d of %0d", fails, test);
        $finish;
    end
endmodule
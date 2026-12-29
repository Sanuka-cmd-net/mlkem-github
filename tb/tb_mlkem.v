// tb_mlkem.v  -  the complete core: KeyGen, Encaps, Decaps against the Python model
// Uses the files of export_encaps.py and export_decaps.py.
// !!! Change the file paths below if your golden folder is somewhere else.
`timescale 1ns/1ps
module tb_mlkem;
    localparam NT = 4;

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

    reg [7:0] dm  [0:NT*32-1];
    reg [3:0] km  [0:NT-1];
    reg [7:0] mm  [0:NT*32-1];
    reg [7:0] ekm [0:NT*1568-1];
    reg [7:0] kk_ [0:NT*32-1];
    reg [7:0] cm  [0:NT*1568-1];
    reg [7:0] dkm [0:NT*3168-1];
    reg [7:0] dcm [0:NT*1568-1];
    reg [7:0] dkk [0:NT*32-1];
    reg [7:0] dkb [0:NT*32-1];

    integer errors = 0;
    integer t_now = 0, job = 0, nc = 0, n_ek = 0, lasts = 0, last_at = -1, wrong = 0;

    // check every output byte:  job 0 = dk of KeyGen, job 1 = ciphertext of Encaps
    always @(posedge clk) if (out_valid) begin
        if (job == 0) begin
            if (nc >= 3168 || out_data !== dkm[t_now*3168 + nc]) wrong = wrong + 1;
        end else if (job == 1) begin
            if (nc >= 1568 || out_data !== cm[t_now*1568 + nc]) wrong = wrong + 1;
        end else
            wrong = wrong + 1;              // Decaps must not send anything
        if (out_is_ek) n_ek = n_ek + 1;
        if (out_last) begin lasts = lasts + 1; last_at = nc; end
        nc = nc + 1;
    end

    task start(input integer t, input integer o, input integer kv);
        integer i;
        begin
            t_now = t; job = o; nc = 0; n_ek = 0; lasts = 0; last_at = -1; wrong = 0;
            for (i = 0; i < 32; i = i + 1) begin
                d[255 - 8*i -: 8] = dm[t*32 + i];
                z[255 - 8*i -: 8] = t*32 + i + 100;
                m[255 - 8*i -: 8] = mm[t*32 + i];
            end
            @(negedge clk); k = kv; op = o; go = 1;
            @(negedge clk); go = 0;
        end
    endtask

    task send(input [7:0] b, inout integer cyc);
        begin
            din_valid = 1; din_data = b;
            while (!din_ready) begin @(negedge clk); cyc = cyc + 1; end
            @(negedge clk); cyc = cyc + 1;
        end
    endtask

    task finish_job(inout integer cyc);
        begin
            din_valid = 0;
            while (busy && cyc < 500000) begin @(negedge clk); cyc = cyc + 1; end
            if (cyc >= 500000) begin errors = errors + 1; $display("ERROR timeout"); end
        end
    endtask

    task keygen(input integer t);
        integer kv, len, cyc;
        begin
            kv = km[t]; len = 768*kv + 96; cyc = 0;
            start(t, 0, kv);
            finish_job(cyc);
            if (wrong != 0 || nc != len || n_ek != 384*kv + 32 || lasts != 1 || last_at != len - 1
                    || key_k !== 256'd0) begin
                errors = errors + 1;
                $display("ERROR keygen %0d: wrong=%0d bytes=%0d ek=%0d", t, wrong, nc, n_ek);
            end else
                $display("keygen %0d (k=%0d): dk %0d bytes ok, %0d clocks", t, kv, nc, cyc);
        end
    endtask

    task encaps(input integer t, input integer bad);
        integer n, kv, clen, cyc, i;
        reg [255:0] want;
        begin
            kv = km[t]; cyc = 0;
            clen = (kv == 2) ? 768 : (kv == 3) ? 1088 : 1568;
            for (i = 0; i < 32; i = i + 1) want[255 - 8*i -: 8] = kk_[t*32 + i];
            start(t, 1, kv);
            for (n = 0; n < 384*kv + 32; n = n + 1)
                send((bad && n < 2) ? 8'hFF : ekm[t*1568 + n], cyc);
            finish_job(cyc);
            if (bad) begin
                if (ek_bad !== 1'b1 || nc != 0 || key_k !== 256'd0) begin
                    errors = errors + 1; $display("ERROR bad ek was not refused");
                end else
                    $display("bad ek refused: ok");
            end else if (ek_bad !== 1'b0 || wrong != 0 || nc != clen || lasts != 1
                         || last_at != clen - 1 || key_k !== want) begin
                errors = errors + 1;
                $display("ERROR encaps %0d: wrong=%0d bytes=%0d", t, wrong, nc);
            end else
                $display("encaps %0d (k=%0d): c and K ok, %0d clocks", t, kv, cyc);
        end
    endtask

    // mode 0: good c   1: one bit of c changed   2: H(ek) inside dk is wrong
    task decaps(input integer t, input integer mode, output integer cyc);
        integer n, kv, dklen, clen, i;
        reg [255:0] want;
        reg [7:0]   b;
        begin
            kv = km[t]; cyc = 0; dklen = 768*kv + 96;
            clen = (kv == 2) ? 768 : (kv == 3) ? 1088 : 1568;
            for (i = 0; i < 32; i = i + 1)
                want[255 - 8*i -: 8] = (mode == 1) ? dkb[t*32 + i] : dkk[t*32 + i];
            start(t, 2, kv);
            for (n = 0; n < dklen + clen; n = n + 1) begin
                b = (n < dklen) ? dkm[t*3168 + n] : dcm[t*1568 + n - dklen];
                if (mode == 1 && n == dklen + 5)   b = b ^ 8'h01;
                if (mode == 2 && n == 768*kv + 32) b = b ^ 8'h01;
                send(b, cyc);
            end
            finish_job(cyc);
            if (mode == 2) begin
                if (dk_bad !== 1'b1 || key_k !== 256'd0 || nc != 0) begin
                    errors = errors + 1; $display("ERROR bad dk was not refused");
                end else
                    $display("bad dk refused: ok");
            end else if (dk_bad !== 1'b0 || nc != 0 || key_k !== want) begin
                errors = errors + 1;
                $display("ERROR decaps %0d mode %0d: K=%h", t, mode, key_k);
            end else
                $display("decaps %0d (k=%0d) %s: key ok, %0d clocks",
                         t, kv, mode ? "wrong c" : "good c ", cyc);
        end
    endtask

    integer t, c_good, c_bad, c_x;
    initial begin
        $readmemh("C:/work/mlkem/golden/kg_d.mem",    dm);
        $readmemh("C:/work/mlkem/golden/kg_k.mem",    km);
        $readmemh("C:/work/mlkem/golden/en_m.mem",    mm);
        $readmemh("C:/work/mlkem/golden/en_ek.mem",   ekm);
        $readmemh("C:/work/mlkem/golden/en_k.mem",    kk_);
        $readmemh("C:/work/mlkem/golden/en_c.mem",    cm);
        $readmemh("C:/work/mlkem/golden/de_dk.mem",   dkm);
        $readmemh("C:/work/mlkem/golden/de_c.mem",    dcm);
        $readmemh("C:/work/mlkem/golden/de_k.mem",    dkk);
        $readmemh("C:/work/mlkem/golden/de_kbad.mem", dkb);
        repeat (3) @(negedge clk);
        rst_n = 1;

        for (t = 0; t < NT; t = t + 1) begin
            keygen(t);
            encaps(t, 0);
            decaps(t, 0, c_good);
            decaps(t, 1, c_bad);
            if (c_good != c_bad) begin
                errors = errors + 1;
                $display("ERROR timing differs: good %0d, wrong %0d", c_good, c_bad);
            end
        end

        start(0, 0, 5);                         // k = 5 does not exist
        repeat (5) @(negedge clk);
        if (busy !== 1'b0) begin errors = errors + 1; $display("ERROR k=5 was accepted"); end
        else $display("k=5 ignored: ok");

        encaps(2, 1);                           // damaged public key
        decaps(1, 2, c_x);                      // damaged secret key
        keygen(0);                              // everything still works afterwards
        encaps(3, 0);

        if (errors == 0) $display("PASS: mlkem (complete ML-KEM core)");
        else             $display("FAIL: %0d errors", errors);
        $finish;
    end
endmodule
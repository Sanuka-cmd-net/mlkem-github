// mlkem.v  -  complete ML-KEM (FIPS 203): KeyGen, Encaps, Decaps for k = 2, 3, 4
//
//   op = 0 : KeyGen   put d, z, k.   Out: dk = dk_pke || ek || H(ek) || z  (768*k + 96 bytes),
//                     out_is_ek = 1 on the bytes of ek (the public key).
//   op = 1 : Encaps   put m, k.      In: ek.          Out: ciphertext c,  key_k = K.
//   op = 2 : Decaps   put k.         In: dk then c.   key_k = K.
//
// Start: when busy = 0 put the inputs, pulse go. k must be 2, 3 or 4 and op 0, 1 or 2,
// otherwise go is ignored.  Input: a byte is taken when din_valid = 1 and din_ready = 1.
// Output: one byte on every clock with out_valid = 1 (NO wait signal), out_last on the last one.
// ek_bad / dk_bad = 1: the key is not valid, key_k must not be used.
// d, z, m, key_k: BYTE 0 AT THE TOP.  d, z and m must come from a good random source.
module mlkem (
    input  wire         clk,
    input  wire         rst_n,
    input  wire         go,
    input  wire [1:0]   op,
    input  wire [7:0]   k,
    input  wire [255:0] d,
    input  wire [255:0] z,
    input  wire [255:0] m,
    output wire         busy,
    input  wire         din_valid,
    input  wire [7:0]   din_data,
    output wire         din_ready,
    output wire         out_valid,
    output wire [7:0]   out_data,
    output wire         out_is_ek,
    output wire         out_last,
    output wire [255:0] key_k,
    output wire         ek_bad,
    output reg          dk_bad
);
    localparam [5:0] ST_IDLE = 5'd0,  ST_SEEDL = 5'd1,  ST_SEEDW = 5'd2,
                     ST_AL   = 5'd3,  ST_AW    = 5'd4,  ST_NL    = 5'd5,  ST_NW = 5'd6,
                     ST_TL   = 5'd7,  ST_TW    = 5'd8,  ST_ML    = 5'd9,  ST_MW = 5'd10,
                     ST_LDL  = 5'd11, ST_LDW   = 5'd12, ST_GL    = 5'd13, ST_GW = 5'd14,
                     ST_UML  = 5'd15, ST_UMW   = 5'd16, ST_IL    = 5'd17, ST_IW = 5'd18,
                     ST_ADL  = 5'd19, ST_ADW   = 5'd20, ST_EML   = 5'd21, ST_EMW = 5'd22,
                     ST_DLL  = 5'd23, ST_DLW   = 5'd24, ST_JL    = 5'd25, ST_JW = 5'd26,
                     ST_MUL  = 5'd27, ST_MUW   = 5'd28, ST_C1    = 5'd29, ST_C2 = 5'd30,
                     ST_FIN  = 5'd31;
    // KeyGen output part
    localparam [5:0] ST_KD = 6'd32, ST_KDW = 6'd33, ST_KE = 6'd34, ST_KEW = 6'd35,
                     ST_KHW = 6'd36, ST_KH = 6'd37, ST_KZ = 6'd38;
    localparam [3:0] SG_NONE = 4'd0, SG_SAMP = 4'd1, SG_CBD = 4'd2, SG_NTT = 4'd3,
                     SG_MAC  = 4'd4, SG_LOAD = 4'd5, SG_ADD = 4'd6, SG_EMIT = 4'd7,
                     SG_DLD  = 4'd8, SG_KOUT = 4'd9;
    // slots used by the encryption part
    localparam [4:0] SL_E2 = 5'd28, SL_MU = 5'd29, SL_U = 5'd30, SL_V = 5'd31;
    // Decaps, decryption part: s_hat in 0..3, u in 4..7, v in 8
    localparam [4:0] SL_CV = 5'd8;

    reg [5:0]   st;
    reg [255:0] z_r, sh;                // sh = the 32 bytes being sent (H(ek), then z)
    reg [4:0]   tcnt;
    reg [3:0]   stage;                  // who may write / read poly_mem now
    reg [1:0]   op_r;
    reg         dec;                    // 1 while Decaps is decrypting
    reg [255:0] key_dec;                // final key of Decaps
    reg [255:0] d_r, m_r;
    reg [7:0]   k_r;
    reg [2:0]   ci, cj;                 // row and column counters
    reg [3:0]   cn;                     // noise polynomial counter
    reg         vph;                    // Encaps: 0 = making u, 1 = making v
    reg         aph;                    // v needs two additions: 0 = + e2, 1 = + mu
    reg [10:0]  ecnt;                   // ek bytes taken
    reg [10:0]  ccnt;                   // ciphertext bytes sent

    wire       enc     = (op_r != 2'd0);                      // Encaps, or Decaps
    wire       is_dec  = (op_r == 2'd2);
    wire [2:0] k3      = k_r[2:0];
    wire       last_j  = (cj == k3 - 3'd1);
    wire       last_i  = (ci == k3 - 3'd1);
    wire [3:0] two_k   = {k3, 1'b0};
    wire [3:0] last_n  = enc ? two_k : two_k - 4'd1;          // encryption has one more (e2)
    wire [4:0] k5      = {2'b00, k3};
    wire [4:0] n_slot  = ({1'b0, cn} < k5)          ? (5'd16 + {1'b0, cn})        // s or y
                       : ({1'b0, cn} < {1'b0,two_k}) ? (5'd20 + {1'b0, cn} - k5)  // e or e1
                       : SL_E2;
    wire [4:0] a_slot  = {ci, cj[1:0]};                        // 4*ci + cj
    wire       eta3    = (k_r == 8'd2) && (!enc || ({1'b0, cn} < k5));

    // compression widths of ML-KEM
    wire [3:0]  du      = (k_r == 8'd4) ? 4'd11 : 4'd10;
    wire [3:0]  dv      = (k_r == 8'd4) ? 4'd5  : 4'd4;
    wire [10:0] ek_len  = ({8'd0, k3} << 8) + ({8'd0, k3} << 7) + 11'd32;       // 384k + 32
    wire [10:0] ct_len  = (k_r == 8'd2) ? 11'd768 : (k_r == 8'd3) ? 11'd1088 : 11'd1568;

    wire       start   = go && (k == 8'd2 || k == 8'd3 || k == 8'd4) && (op != 2'd3);
    wire       ko_busy, ko_valid, ko_last, ld_bad;
    wire [7:0] ko_data;
    wire [11:0] ko_ra;

    // ---------------------------------------------------------------- the engines: busy + start
    wire seed_busy, samp_busy, cbd_busy, ntt_busy, mac_busy;
    wire ld_busy, g_busy, h_busy, add_busy, em_busy, dl_busy, ck_busy;

    wire g_seed = (st == ST_SEEDL);
    wire g_a    = (st == ST_AL);
    wire g_n    = (st == ST_NL);
    wire g_t    = (st == ST_TL);
    wire g_i    = (st == ST_IL);
    wire g_m    = (st == ST_ML) || (st == ST_UML);
    wire g_ld   = (st == ST_LDL);
    wire g_g    = (st == ST_GL);
    wire g_ad   = (st == ST_ADL);
    wire g_em   = (st == ST_EML);
    wire g_dl   = (st == ST_DLL);
    wire g_mu   = (st == ST_MUL);
    wire g_j    = (st == ST_JL);

    // ---------------------------------------------------------------- the shared sponge
    wire       sp_init_ready, sp_in_ready, sp_out_valid;
    wire [7:0] sp_out_data;
    wire       seed_init, seed_ivalid, seed_fin, seed_oready;
    wire       samp_init, samp_ivalid, samp_fin, samp_oready;
    wire       cbd_init,  cbd_ivalid,  cbd_fin,  cbd_oready;
    wire       g_init,    g_ivalid,    g_fin,    g_oready;
    wire       h_init,    h_ivalid,    h_fin,    h_oready;
    wire [1:0] seed_mode, samp_mode, cbd_mode, g_mode, h_mode;
    wire [7:0] seed_idata, samp_idata, cbd_idata, g_idata, h_idata;
    wire       j_init, j_ivalid, j_fin, j_oready;
    wire [1:0] j_mode;
    wire [7:0] j_idata;

    wire       sp_init      = seed_init   | samp_init   | cbd_init   | g_init   | h_init   | j_init;
    wire       sp_in_valid  = seed_ivalid | samp_ivalid | cbd_ivalid | g_ivalid | h_ivalid | j_ivalid;
    wire       sp_in_fin    = seed_fin    | samp_fin    | cbd_fin    | g_fin    | h_fin    | j_fin;
    wire       sp_out_ready = seed_oready | samp_oready | cbd_oready | g_oready | h_oready | j_oready;
    wire [1:0] sp_mode      = seed_busy ? seed_mode  : samp_busy ? samp_mode  :
                              cbd_busy  ? cbd_mode   : g_busy    ? g_mode     :
                              ck_busy   ? j_mode     : h_mode;
    wire [7:0] sp_in_data   = seed_busy ? seed_idata : samp_busy ? samp_idata :
                              cbd_busy  ? cbd_idata  : g_busy    ? g_idata    :
                              ck_busy   ? j_idata    : h_idata;

    keccak_sponge u_sp (
        .clk(clk), .rst_n(rst_n),
        .init(sp_init), .mode(sp_mode), .init_ready(sp_init_ready),
        .in_valid(sp_in_valid), .in_data(sp_in_data), .in_fin(sp_in_fin), .in_ready(sp_in_ready),
        .out_valid(sp_out_valid), .out_data(sp_out_data), .out_ready(sp_out_ready));

    // ---------------------------------------------------------------- hashing engines
    wire [255:0] rho_seed, sigma_seed, rho_ek, g_r, hek, g_k;
    wire [255:0] rho_dk, h_dk, z_dk, k_bar;

    keygen_seed_sh u_seed (
        .clk(clk), .rst_n(rst_n), .go(g_seed), .d(d_r), .k(k_r),
        .rho(rho_seed), .sigma(sigma_seed), .busy(seed_busy),
        .sp_init(seed_init), .sp_mode(seed_mode), .sp_init_ready(sp_init_ready),
        .sp_in_valid(seed_ivalid), .sp_in_data(seed_idata), .sp_in_fin(seed_fin),
        .sp_in_ready(sp_in_ready),
        .sp_out_valid(sp_out_valid), .sp_out_data(sp_out_data), .sp_out_ready(seed_oready));

    wire [255:0] rho_w = is_dec ? rho_dk : enc ? rho_ek : rho_seed;
    wire         s_valid, c_valid;
    wire [11:0]  s_data, c_data;
    wire [7:0]   s_idx, c_idx;

    // encryption needs the transposed matrix: row and column are swapped
    shake128_sampler_sh u_samp (
        .clk(clk), .rst_n(rst_n), .go(g_a), .rho(rho_w),
        .col_j({5'd0, enc ? ci : cj}), .row_i({5'd0, enc ? cj : ci}), .out_ready(1'b1),
        .out_valid(s_valid), .out_data(s_data), .out_idx(s_idx), .busy(samp_busy),
        .sp_init(samp_init), .sp_mode(samp_mode), .sp_init_ready(sp_init_ready),
        .sp_in_valid(samp_ivalid), .sp_in_data(samp_idata), .sp_in_fin(samp_fin),
        .sp_in_ready(sp_in_ready),
        .sp_out_valid(sp_out_valid), .sp_out_data(sp_out_data), .sp_out_ready(samp_oready));

    shake256_cbd_sh u_cbd (
        .clk(clk), .rst_n(rst_n), .go(g_n), .sigma(enc ? g_r : sigma_seed),
        .nbyte({4'd0, cn}), .eta3(eta3), .out_ready(1'b1),
        .out_valid(c_valid), .out_data(c_data), .out_idx(c_idx), .busy(cbd_busy),
        .sp_init(cbd_init), .sp_mode(cbd_mode), .sp_init_ready(sp_init_ready),
        .sp_in_valid(cbd_ivalid), .sp_in_data(cbd_idata), .sp_in_fin(cbd_fin),
        .sp_in_ready(sp_in_ready),
        .sp_out_valid(sp_out_valid), .sp_out_data(sp_out_data), .sp_out_ready(cbd_oready));

    encaps_g u_g (
        .clk(clk), .rst_n(rst_n), .go(g_g), .m(m_r), .hek(is_dec ? h_dk : hek), .key_k(g_k), .r(g_r),
        .busy(g_busy),
        .sp_init(g_init), .sp_mode(g_mode), .sp_init_ready(sp_init_ready),
        .sp_in_valid(g_ivalid), .sp_in_data(g_idata), .sp_in_fin(g_fin),
        .sp_in_ready(sp_in_ready),
        .sp_out_valid(sp_out_valid), .sp_out_data(sp_out_data), .sp_out_ready(g_oready));

    // ---------------------------------------------------------------- loading ek and m
    wire        ld_ready, ld_we_e, ld_we_o;
    wire [11:0] ld_wa;
    wire [23:0] ld_wd;

    encaps_load u_load (
        .clk(clk), .rst_n(rst_n), .go(g_ld), .k(k_r), .m(m_r),
        .in_valid(din_valid), .in_data(din_data), .in_ready(ld_ready),
        .rho(rho_ek), .ek_bad(ld_bad), .busy(ld_busy),
        .we_e(ld_we_e), .we_o(ld_we_o), .w_addr(ld_wa), .w_data(ld_wd));

    // ---------------------------------------------------------------- loading dk and c, and mu
    wire        dl_ready, dl_is_ek, dl_ek_last, dl_is_c, dl_we_e, dl_we_o;
    wire [11:0] dl_wa;
    wire [23:0] dl_wd;

    decaps_load u_dload (
        .clk(clk), .rst_n(rst_n), .go(g_dl), .go_mu(g_mu), .k(k_r), .m(m_r),
        .in_valid(din_valid), .in_data(din_data), .in_ready(dl_ready),
        .is_ek(dl_is_ek), .ek_last(dl_ek_last), .is_c(dl_is_c), .c_last(),
        .rho(rho_dk), .h(h_dk), .z(z_dk), .busy(dl_busy),
        .we_e(dl_we_e), .we_o(dl_we_o), .w_addr(dl_wa), .w_data(dl_wd));

    assign din_ready = ld_ready | dl_ready;
    wire   ek_take   = din_valid && ld_ready;

    // every ek byte also goes into H(ek)
    wire   kg_ek = (st == ST_KEW) && ko_valid;
    ek_hash u_hash (
        .clk(clk), .rst_n(rst_n),
        .in_valid(ek_take | dl_is_ek | kg_ek), .in_data(kg_ek ? ko_data : din_data),
        .in_last(dl_is_ek ? dl_ek_last : kg_ek ? ko_last : (ecnt == ek_len - 11'd1)),
        .h(hek), .busy(h_busy),
        .sp_init(h_init), .sp_mode(h_mode), .sp_init_ready(sp_init_ready),
        .sp_in_valid(h_ivalid), .sp_in_data(h_idata), .sp_in_fin(h_fin),
        .sp_in_ready(sp_in_ready), .sp_out_valid(sp_out_valid), .sp_out_data(sp_out_data),
        .sp_out_ready(h_oready));

    // ---------------------------------------------------------------- J(z||c) and compare
    wire       em_valid;
    wire [7:0] em_data;
    wire       match;

    decaps_check u_check (
        .clk(clk), .rst_n(rst_n), .clear(start && !busy), .c_valid(dl_is_c), .c_data(din_data),
        .go_j(g_j), .z(z_dk), .k_bar(k_bar), .busy(ck_busy),
        .cmp_valid(em_valid && is_dec && !dec), .cmp_data(em_data), .match(match),
        .sp_init(j_init), .sp_mode(j_mode), .sp_init_ready(sp_init_ready),
        .sp_in_valid(j_ivalid), .sp_in_data(j_idata), .sp_in_fin(j_fin),
        .sp_in_ready(sp_in_ready), .sp_out_valid(sp_out_valid), .sp_out_data(sp_out_data),
        .sp_out_ready(j_oready));
        

    assign ek_bad = (op_r == 2'd1) && ld_bad;
    wire [23:0] ra_data;
    // nothing old is shown: only Encaps and Decaps have a key
    assign key_k  = is_dec ? key_dec : (op_r == 2'd1 && !ld_bad) ? g_k : 256'd0;

    // ---------------------------------------------------------------- KeyGen: the key bytes
    keygen_out u_kout (
        .clk(clk), .rst_n(rst_n), .go(st == ST_KD || st == ST_KE), .sel(st == ST_KD), .k(k_r),
        .rho(rho_seed), .xr_addr(ko_ra), .xr_data(ra_data), .busy(ko_busy),
        .out_valid(ko_valid), .out_data(ko_data), .out_last(ko_last));

    // ---------------------------------------------------------------- arithmetic engines
    wire [11:0] nx_ra, nx_wa, mc_ra, mc_rb, mc_rc, mc_wa, ad_ra, ad_rb, ad_wa, em_ra;
    wire        nx_we_e, nx_we_o, mc_we_e, mc_we_o, ad_we_e, ad_we_o;
    wire [23:0] nx_wd, mc_wd, ad_wd, rb_data, rc_data;

    // NTT: KeyGen does s and e, encryption does y, u, v, decryption does u and s*u
    wire       inv_now  = (st == ST_IL);
    wire [4:0] res_slot = vph ? SL_V : SL_U;

    poly_ntt_xfer u_ntt (
        .clk(clk), .rst_n(rst_n), .go(g_t | g_i), .slot(g_i ? res_slot : dec ? (5'd4 + {1'b0, cn}) : n_slot),
        .inv(inv_now),
        .busy(ntt_busy), .ra_addr(nx_ra), .ra_data(ra_data),
        .we_e(nx_we_e), .we_o(nx_we_o), .w_addr(nx_wa), .w_data(nx_wd));

    // KeyGen : t[i] = (j==0 ? e[i] : t[i]) + A[i][j]*s[j]
    // encrypt: u    = (j==0 ? 0    : u)    + AT[i][j]*y[j]      v = ... + t[j]*y[j]
    // decrypt: acc  = (j==0 ? 0    : acc)  + s[j]*u[j]
    wire [4:0] kg_c  = (cj == 3'd0) ? (5'd20 + {2'b00, ci}) : (5'd24 + {2'b00, ci});
    wire [4:0] mac_a = dec ? {2'b00, cj} : (enc && vph) ? (5'd24 + {2'b00, cj}) : a_slot;
    wire [4:0] mac_b = dec ? (5'd4 + {2'b00, cj}) : (5'd16 + {2'b00, cj});
    wire [4:0] mac_c = enc ? res_slot : kg_c;
    wire [4:0] mac_d = enc ? res_slot : (5'd24 + {2'b00, ci});

    poly_mac u_mac (
        .clk(clk), .rst_n(rst_n), .go(g_m),
        .src_a(mac_a), .src_b(mac_b), .src_c(mac_c), .dst(mac_d),
        .use_c(!enc || cj != 3'd0), .busy(mac_busy),
        .ra_addr(mc_ra), .rb_addr(mc_rb), .rc_addr(mc_rc),
        .ra_data(ra_data), .rb_data(rb_data), .rc_data(rc_data),
        .we_e(mc_we_e), .we_o(mc_we_o), .w_addr(mc_wa), .w_data(mc_wd));

    wire [4:0] add_b = !vph ? (5'd20 + {2'b00, ci}) : (aph ? SL_MU : SL_E2);

    poly_add_unit u_add (
        .clk(clk), .rst_n(rst_n), .go(g_ad), .sub(dec),              // decrypt: w = v - s*u
        .src_a(dec ? SL_CV : res_slot), .src_b(dec ? res_slot : add_b), .dst(res_slot),
        .busy(add_busy),
        .ra_addr(ad_ra), .rb_addr(ad_rb), .ra_data(ra_data), .rb_data(rb_data),
        .we_e(ad_we_e), .we_o(ad_we_o), .w_addr(ad_wa), .w_data(ad_wd));

    encaps_emit u_emit (
        .clk(clk), .rst_n(rst_n), .go(g_em), .slot(res_slot),
        .d(dec ? 4'd1 : vph ? dv : du), .busy(em_busy),
        .ra_addr(em_ra), .ra_data(ra_data), .out_valid(em_valid), .out_data(em_data));

    // one output stream: the ciphertext (Encaps) or dk (KeyGen)
    wire ct_valid = em_valid && (op_r == 2'd1);
    wire tail     = (st == ST_KH) || (st == ST_KZ);

    assign out_valid = ct_valid | ko_valid | tail;
    assign out_data  = tail ? sh[255:248] : ko_valid ? ko_data : em_data;
    assign out_is_ek = kg_ek;
    assign out_last  = (ct_valid && (ccnt == ct_len - 11'd1)) || (st == ST_KZ && tcnt == 5'd31);

    // ---------------------------------------------------------------- sampler/noise -> memory
    wire        w_valid = (stage == SG_SAMP) ? s_valid : (stage == SG_CBD) ? c_valid : 1'b0;
    wire [11:0] w_coef  = (stage == SG_SAMP) ? s_data  : c_data;
    wire [7:0]  w_idx   = (stage == SG_SAMP) ? s_idx   : c_idx;
    wire [4:0]  w_slot  = (stage == SG_SAMP) ? a_slot  : n_slot;
    wire        sm_we_e, sm_we_o;
    wire [11:0] sm_wa;
    wire [23:0] sm_wd;

    coef_wr_adapter u_ad (.slot(w_slot), .out_valid(w_valid), .out_data(w_coef),
                          .out_idx(w_idx), .we_e(sm_we_e), .we_o(sm_we_o),
                          .w_addr(sm_wa), .w_data(sm_wd));

    // ---------------------------------------------------------------- the memory and its ports
    reg        we_e, we_o;
    reg [11:0] wa, ra;
    reg [23:0] wd;

    always @(*) begin
        case (stage)
            SG_SAMP, SG_CBD: begin we_e = sm_we_e; we_o = sm_we_o; wa = sm_wa; wd = sm_wd; end
            SG_NTT:          begin we_e = nx_we_e; we_o = nx_we_o; wa = nx_wa; wd = nx_wd; end
            SG_MAC:          begin we_e = mc_we_e; we_o = mc_we_o; wa = mc_wa; wd = mc_wd; end
            SG_LOAD:         begin we_e = ld_we_e; we_o = ld_we_o; wa = ld_wa; wd = ld_wd; end
            SG_ADD:          begin we_e = ad_we_e; we_o = ad_we_o; wa = ad_wa; wd = ad_wd; end
            SG_DLD:          begin we_e = dl_we_e; we_o = dl_we_o; wa = dl_wa; wd = dl_wd; end
            default:         begin we_e = 1'b0;    we_o = 1'b0;    wa = mc_wa; wd = mc_wd; end
        endcase
        case (stage)
            SG_NTT:  ra = nx_ra;
            SG_MAC:  ra = mc_ra;
            SG_ADD:  ra = ad_ra;
            SG_EMIT: ra = em_ra;
            SG_KOUT: ra = ko_ra;
            default: ra = 12'd0;
        endcase
    end

    wire [11:0] rb = (stage == SG_ADD) ? ad_rb : mc_rb;

    poly_mem #(.NSLOT(32)) u_mem (.clk(clk), .we_e(we_e), .we_o(we_o), .w_addr(wa), .w_data(wd),
                                  .ra_addr(ra), .rb_addr(rb), .rc_addr(mc_rc),
                                  .ra_data(ra_data), .rb_data(rb_data), .rc_data(rc_data));

    assign busy    = (st != ST_IDLE);

    // ---------------------------------------------------------------- the sequencer
    always @(posedge clk) begin
        if (!rst_n) begin
            st    <= ST_IDLE;
            stage <= SG_NONE;
            op_r  <= 2'd0;
            dec   <= 1'b0;
            dk_bad  <= 1'b0;
            key_dec <= 256'd0;
            tcnt  <= 5'd0;
            ci    <= 3'd0;
            cj    <= 3'd0;
            cn    <= 4'd0;
            vph   <= 1'b0;
            aph   <= 1'b0;
            ecnt  <= 11'd0;
            ccnt  <= 11'd0;
        end else begin
            if (ek_take)  ecnt <= ecnt + 11'd1;
            if (ct_valid) ccnt <= ccnt + 11'd1;
            if (em_valid && dec) m_r <= {m_r[247:0], em_data};      // m' from decryption

            case (st)
                ST_IDLE: begin
                    stage <= SG_NONE;
                    if (start) begin
                        op_r <= op;
                        z_r  <= z;
                        d_r  <= d;
                        m_r  <= m;
                        k_r  <= k;
                        ecnt <= 11'd0;
                        ccnt <= 11'd0;
                        vph  <= 1'b0;
                        dec  <= 1'b0;
                        dk_bad  <= 1'b0;
                        key_dec <= 256'd0;
                        st   <= (op == 2'd2) ? ST_DLL : (op == 2'd1) ? ST_LDL : ST_SEEDL;
                    end
                end

                // ---------- KeyGen: seeds
                ST_SEEDL: st <= ST_SEEDW;
                ST_SEEDW: if (!seed_busy) begin ci <= 3'd0; cj <= 3'd0; st <= ST_AL; end

                // ---------- Encaps: ek and m in, H(ek), then (K, r)
                ST_LDL: begin stage <= SG_LOAD; st <= ST_LDW; end
                ST_LDW: if (!ld_busy && !h_busy) begin
                            stage <= SG_NONE;
                            st    <= ek_bad ? ST_IDLE : ST_GL;
                        end
                ST_GL:  st <= ST_GW;
                ST_GW:  if (!g_busy) begin ci <= 3'd0; cj <= 3'd0; st <= ST_AL; end

                // ---------- Decaps: dk and c in, H(ek) check, J(z||c)
                ST_DLL: begin stage <= SG_DLD; st <= ST_DLW; end
                ST_DLW: if (!dl_busy && !h_busy) begin
                            stage <= SG_NONE;
                            if (hek != h_dk) begin dk_bad <= 1'b1; st <= ST_IDLE; end
                            else             st <= ST_JL;
                        end
                ST_JL:  st <= ST_JW;
                ST_JW:  if (!ck_busy) begin dec <= 1'b1; cn <= 4'd0; st <= ST_TL; end

                // ---------- Decaps: m' is ready -> mu, then (K', r') and encrypt again
                ST_MUL: begin stage <= SG_DLD; st <= ST_MUW; end
                ST_MUW: if (!dl_busy) begin stage <= SG_NONE; st <= ST_GL; end

                // ---------- Decaps: choose the key, without any branch on the result
                ST_C1:  st <= ST_C2;
                ST_C2:  st <= ST_FIN;
                ST_FIN: begin
                            key_dec <= match ? g_k : k_bar;
                            stage   <= SG_NONE;
                            st      <= ST_IDLE;
                        end

                // ---------- matrix A (encryption: transposed)
                ST_AL: begin stage <= SG_SAMP; st <= ST_AW; end
                ST_AW: if (!samp_busy) begin
                           if (!last_j)      begin cj <= cj + 3'd1; st <= ST_AL; end
                           else if (!last_i) begin cj <= 3'd0; ci <= ci + 3'd1; st <= ST_AL; end
                           else              begin cj <= 3'd0; cn <= 4'd0; st <= ST_NL; end
                       end

                // ---------- noise
                ST_NL: begin stage <= SG_CBD; st <= ST_NW; end
                ST_NW: if (!cbd_busy) begin
                           if (cn == last_n) begin cn <= 4'd0; st <= ST_TL; end
                           else              begin cn <= cn + 4'd1; st <= ST_NL; end
                       end

                // ---------- forward NTT: KeyGen s and e (2k), encrypt y (k), decrypt u (k)
                ST_TL: begin stage <= SG_NTT; st <= ST_TW; end
                ST_TW: if (!ntt_busy) begin
                           if (cn == (enc ? {1'b0, k3} - 4'd1 : last_n)) begin
                               ci <= 3'd0; cj <= 3'd0;
                               st <= enc ? ST_UML : ST_ML;
                           end else begin
                               cn <= cn + 4'd1;
                               st <= ST_TL;
                           end
                       end

                // ---------- KeyGen: t = A s + e
                ST_ML: begin stage <= SG_MAC; st <= ST_MW; end
                ST_MW: if (!mac_busy) begin
                           if (!last_j)      begin cj <= cj + 3'd1; st <= ST_ML; end
                           else if (!last_i) begin cj <= 3'd0; ci <= ci + 3'd1; st <= ST_ML; end
                           else              begin st <= ST_KD; end
                       end

                // ---------- KeyGen: send dk_pke, ek, H(ek), z
                ST_KD:  begin stage <= SG_KOUT; st <= ST_KDW; end
                ST_KDW: if (!ko_busy) st <= ST_KE;
                ST_KE:  st <= ST_KEW;
                ST_KEW: if (!ko_busy) st <= ST_KHW;
                ST_KHW: if (!h_busy) begin
                            sh    <= hek;
                            tcnt  <= 5'd0;
                            stage <= SG_NONE;
                            st    <= ST_KH;
                        end
                ST_KH:  begin
                            tcnt <= tcnt + 5'd1;                  // wraps to 0 after 31
                            sh   <= {sh[247:0], 8'd0};
                            if (tcnt == 5'd31) begin sh <= z_r; st <= ST_KZ; end
                        end
                ST_KZ:  begin
                            tcnt <= tcnt + 5'd1;
                            sh   <= {sh[247:0], 8'd0};
                            if (tcnt == 5'd31) st <= ST_IDLE;
                        end

                // ---------- multiply, inverse NTT, add or subtract, send out
                ST_UML: begin stage <= SG_MAC; st <= ST_UMW; end
                ST_UMW: if (!mac_busy) begin
                            if (!last_j) begin cj <= cj + 3'd1; st <= ST_UML; end
                            else         begin cj <= 3'd0; st <= ST_IL; end
                        end
                ST_IL:  begin stage <= SG_NTT; st <= ST_IW; end
                ST_IW:  if (!ntt_busy) begin aph <= 1'b0; st <= ST_ADL; end
                ST_ADL: begin stage <= SG_ADD; st <= ST_ADW; end
                ST_ADW: if (!add_busy) begin
                            if (vph && !aph) begin aph <= 1'b1; st <= ST_ADL; end
                            else                  st <= ST_EML;
                        end
                ST_EML: begin stage <= SG_EMIT; st <= ST_EMW; end
                ST_EMW: if (!em_busy) begin
                            if (dec)          begin dec <= 1'b0; stage <= SG_NONE; st <= ST_MUL; end
                            else if (vph)     begin stage <= SG_NONE; st <= is_dec ? ST_C1 : ST_IDLE; end
                            else if (!last_i) begin ci <= ci + 3'd1; st <= ST_UML; end
                            else              begin vph <= 1'b1; st <= ST_UML; end
                        end

                default: st <= ST_IDLE;
            endcase
        end
    end
endmodule
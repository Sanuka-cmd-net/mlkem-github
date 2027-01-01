# Post-Quantum Cryptography Core [ML-KEM (FIPS 203)] KeyGen, Encaps, Decaps.

A compact FPGA core for **ML-KEM**, the NIST post-quantum key-encapsulation standard.
**KeyGen, Encaps and Decaps** for **ML-KEM-512, 768 and 1024** run on one core with one shared set of engines.
The parameter set is chosen at run time.

| | |
|---|---|
| Standard | FIPS 203 (ML-KEM) |
| NIST ACVP sample vectors | **240 / 240 pass** (RTL simulation) |
| Device | AMD Artix-7 `xc7a200tsbv484-2L` |
| Size | 12,525 LUT, 10,363 FF, 12 BRAM, 17 DSP |
| Clock | 100 MHz, timing met (WNS +0.363 ns) |
| ML-KEM-768 Decaps | about 42,000 clocks (0.42 ms) |

> Verified in simulation and Vivado implementation only. It has **not** run on a physical board.

## Contents

[What ML-KEM does](#what-ml-kem-does) · [Architecture](#architecture) · [Inside the engines](#inside-the-engines) · [Memory map](#memory-map) · [Performance](#performance) · [Resources and timing](#resources-and-timing) · [Design decisions](#design-decisions) · [Debug journal](#debug-journal) · [Verification](#verification) · [Screenshots](#screenshots) · [Interface](#interface-of-mlkem) · [How to run](#how-to-run) · [Limitations](#limitations)

## What ML-KEM does

ML-KEM lets two sides agree on a 256-bit secret over an open channel, and is designed to resist quantum computers.

```mermaid
sequenceDiagram
    participant A as Receiver
    participant B as Sender
    A->>A: KeyGen(d, z) gives ek (public) and dk (secret)
    A->>B: ek
    B->>B: Encaps(ek, m) gives c and K
    B->>A: c
    A->>A: Decaps(dk, c) gives the same K
```


| Parameter set | k | η1 / η2 | du / dv | `ek` | `dk` | `c` |
|---|---|---|---|---|---|---|
| ML-KEM-512 | 2 | 3 / 2 | 10 / 4 | 800 B | 1,632 B | 768 B |
| ML-KEM-768 | 3 | 2 / 2 | 10 / 4 | 1,184 B | 2,400 B | 1,088 B |
| ML-KEM-1024 | 4 | 2 / 2 | 11 / 5 | 1,568 B | 3,168 B | 1,568 B |

The math works on polynomials of 256 coefficients modulo q = 3329. `k` sets how many polynomials make a vector, so the matrix A has k × k of them.

## Architecture

```mermaid
flowchart LR
    IN[din bytes] --> LOAD[encaps_load / decaps_load]
    SEQ[Sequencer in mlkem.v] --- MEM
    LOAD --> MEM[(poly_mem<br/>32 polynomial slots)]
    SP[One keccak_sponge] --> SAMP[Matrix and noise samplers]
    SAMP --> MEM
    MEM <--> NTT[NTT / inverse NTT]
    MEM <--> MAC[Multiply-accumulate]
    MEM <--> ADD[Add / subtract]
    MEM --> OUT[encaps_emit / keygen_out]
    OUT --> OB[out bytes]
    SP --- HASH[seed, H, G, J]
    OUT --> CHK[decaps_check]
    CHK --> K[key_k]
    HASH --> K
```

One sequencer runs the engines **one at a time**. That choice is what keeps the core small:
every hash and sampler shares a single Keccak, and every polynomial lives in one memory.

### The three operations

| Operation | Steps |
|---|---|
| KeyGen | seeds from SHA3-512, sample matrix A, sample noise s and e, NTT, t = A·s + e, send `dk` (which contains `ek`, H(ek) and z) |
| Encaps | load `ek` and m, H(ek), (K, r) from G, sample A (transposed) and noise, NTT, multiply, inverse NTT, add, compress and send `c` |
| Decaps | load `dk` and `c`, check H(ek), J(z‖c), decrypt to m′, encrypt again, compare with `c`, choose the key |

### Modules

| Module | Job |
|---|---|
| `mlkem.v` | **Top.** Sequencer, port sharing, input and output streams |
| `keccak_round`, `keccak_f`, `keccak_sponge` | SHA3-256, SHA3-512, SHAKE128, SHAKE256 |
| `keygen_seed_sh`, `encaps_g`, `ek_hash` | (ρ, σ) from the seed, (K, r) from G, H(ek) |
| `shake128_sampler_sh`, `sample_ntt` | Matrix A by rejection sampling |
| `shake256_cbd_sh`, `cbd_unit` | Small noise polynomials |
| `ntt_core`, `ntt_bfly`, `ntt_addr_gen`, `ntt_bank_mem`, `ntt_zeta_rom`, `modmul` | NTT and inverse NTT, one butterfly per clock |
| `poly_ntt_xfer` | Runs the NTT on a polynomial in `poly_mem`, in place |
| `poly_mac`, `poly_basemul_unit`, `basecase_mul` | Multiply-accumulate in the NTT domain |
| `poly_add_unit`, `poly_addsub` | Polynomial add and subtract |
| `compress_unit`, `decompress_unit`, `byte_encode_unit`, `byte_decode_unit` | FIPS 203 compression and byte packing |
| `poly_mem`, `coef_wr_adapter` | Polynomial storage and writing into it |
| `encaps_load`, `decaps_load`, `encaps_emit`, `keygen_out` | Byte streams in and out |
| `decaps_check` | Stores `c`, compares the re-encryption, computes J(z‖c) |

Modular reduction uses multiply-and-shift, with no divider.

## Inside the engines

### NTT
Polynomial multiplication is done in the NTT domain (FIPS 203 Algorithms 9 to 11).

* **One butterfly per clock**, 7 stages × 128 butterflies. A transform takes 952 clocks in `ntt_core`, about 1,470 including the copy from and to `poly_mem`.
* **Two memory banks without conflicts:** coefficient address `A` lives in bank `^A` (parity of its bits). The two inputs of any butterfly differ in one address bit, so they are always in different banks.
* The same pipeline does the forward and inverse transforms. The final 1/128 scaling is merged into the last inverse stage, so it needs no extra pass.
* `ntt_bfly` has a latency of 6 clocks, including the 4-clock `modmul`.

### Modular arithmetic
There is no divider anywhere. Reductions use a multiply and shift, for example
`q' = (x × 5039) >> 24`, `r = x − q' × 3329`, followed by one conditional subtraction.
Compression uses the same idea: `floor(t / 3329) = (t × 161271) >> 29`. The constants were checked over the full input range in Python.

### Keccak
* `keccak_round` is pure combinational logic; `keccak_f` runs 24 rounds, one per clock (25 clocks per permutation).
* `keccak_sponge` gives all four functions ML-KEM needs, byte by byte, selected by `mode`.
* There is **one** sponge. Each hashing engine exposes the same `sp_*` port group, and the top level connects whichever engine is busy.

### Samplers
* **Matrix A** is never stored as a key. It is regenerated from ρ with SHAKE128 and rejection sampling (values ≥ 3329 are thrown away), about 900 clocks per polynomial.
* **Noise** comes from SHAKE256 and a centered binomial distribution: 449 clocks per polynomial for η = 2, 539 for η = 3.

### Decapsulation
`decaps_check` keeps the received `c`, re-computes the ciphertext from the decrypted message and compares **every byte** without stopping at the first difference. Both candidate keys (K′ and J(z‖c)) are always computed, and one is selected at the end. A wrong ciphertext is not reported as an error; it just gives an unrelated key.

## Memory map

`poly_mem` holds 32 slots. A slot is one polynomial: 128 words of 24 bits, two 12-bit coefficients per word, with 1 write port and 3 read ports.

| Slots | KeyGen and encryption | Decryption (first part of Decaps) |
|---|---|---|
| 0 to 15 | matrix A, at `4i + j` | 0 to 3: ŝ, 4 to 7: u, 8: v |
| 16 to 19 | s or y | free |
| 20 to 23 | e or e1 | free |
| 24 to 27 | t̂ | t̂ |
| 28 to 31 | e2, μ, u, v (encryption) | μ is written to 29 at the end |

Decaps reuses slots 0 to 8: the decryption values are finished before matrix A is sampled again for the re-encryption.

## Performance

Clock cycles from `go` until `busy` falls, **including input byte transfer** with no gaps.
Measured with `tb/tb_cycles.v` in Icarus Verilog. Counts change slightly with the data, mainly because matrix sampling rejects some values.

| Parameter set | KeyGen | Encaps | Decaps |
|---|---|---|---|
| ML-KEM-512 | 16,078 (0.16 ms) | 19,612 (0.20 ms) | 28,347 (0.28 ms) |
| ML-KEM-768 | 26,440 (0.26 ms) | 30,551 (0.31 ms) | 42,046 (0.42 ms) |
| ML-KEM-1024 | 39,219 (0.39 ms) | 43,855 (0.44 ms) | 58,430 (0.58 ms) |

Times assume 100 MHz. A valid and a tampered ciphertext took exactly the same number of clocks in all three parameter sets.

### Where the clocks go

Measured by counting the sequencer state on every busy clock. The totals equal the table above.

**KeyGen**

| Stage | 512 | 768 | 1024 |
|---|---|---|---|
| Seed hash, G | 128 (1%) | 128 (0%) | 128 (0%) |
| Sample matrix A | 3,699 (23%) | 8,145 (31%) | 14,372 (37%) |
| Sample noise | 2,156 (13%) | 2,694 (10%) | 3,592 (9%) |
| Forward NTT | 5,880 (37%) | 8,820 (33%) | 11,760 (30%) |
| Multiply-accumulate | 552 (3%) | 1,242 (5%) | 2,208 (6%) |
| Send keys (KeyGen) | 3,663 (23%) | 5,411 (20%) | 7,159 (18%) |
| **Total busy** | **16,078** | **26,440** | **39,219** |

**Encaps**

| Stage | 512 | 768 | 1024 |
|---|---|---|---|
| Load key / ciphertext, H(ek) | 2,305 (12%) | 3,407 (11%) | 4,509 (10%) |
| Seed hash, G | 159 (1%) | 159 (1%) | 159 (0%) |
| Sample matrix A | 3,699 (19%) | 8,145 (27%) | 14,372 (33%) |
| Sample noise | 2,425 (12%) | 3,143 (10%) | 4,041 (9%) |
| Forward NTT | 2,940 (15%) | 4,410 (14%) | 5,880 (13%) |
| Multiply-accumulate | 828 (4%) | 1,656 (5%) | 2,760 (6%) |
| Inverse NTT | 4,410 (22%) | 5,880 (19%) | 7,350 (17%) |
| Add / subtract | 528 (3%) | 660 (2%) | 792 (2%) |
| Compress and encode | 2,318 (12%) | 3,091 (10%) | 3,992 (9%) |
| **Total busy** | **19,612** | **30,551** | **43,855** |

**Decaps**

| Stage | 512 | 768 | 1024 |
|---|---|---|---|
| Load key / ciphertext, H(ek) | 4,195 (15%) | 6,051 (14%) | 8,067 (14%) |
| Seed hash, G | 159 (1%) | 159 (0%) | 159 (0%) |
| J(z‖c) | 993 (4%) | 1,391 (3%) | 1,949 (3%) |
| Sample matrix A | 3,699 (13%) | 8,145 (19%) | 14,372 (25%) |
| Sample noise | 2,425 (9%) | 3,143 (7%) | 4,041 (7%) |
| Forward NTT | 5,880 (21%) | 8,820 (21%) | 11,760 (20%) |
| Multiply-accumulate | 1,104 (4%) | 2,070 (5%) | 3,312 (6%) |
| Inverse NTT | 5,880 (21%) | 7,350 (17%) | 8,820 (15%) |
| Add / subtract | 660 (2%) | 792 (2%) | 924 (2%) |
| Compress and encode | 3,090 (11%) | 3,863 (9%) | 4,764 (8%) |
| Decode message, choose key | 262 (1%) | 262 (1%) | 262 (0%) |
| **Total busy** | **28,347** | **42,046** | **58,430** |
**What this shows:** the NTT and the matrix sampling dominate. Sampling grows with k², so it becomes the largest cost at ML-KEM-1024. A second butterfly in the NTT and overlapping the sampler with arithmetic would be the first speed-ups to try.

## Resources and timing

Vivado 2025.2, post-route, out-of-context.

| Resource | Used | Of device |
|---|---|---|
| LUT | 12,525 | 9.3 % |
| Flip-flop | 10,363 | 3.9 % |
| Block RAM (36 Kb tiles) | 12 | 3.3 % |
| DSP48E1 | 17 | 2.3 % |

Setup slack +0.363 ns, hold slack +0.096 ns, 0 failing endpoints of 20,846.
Because the run is out-of-context, input and output port delays are **not** constrained. Full reports are in `reports/`.

### LUT by block

From `reports/util_hierarchy.rpt`, rounded shares of 12,525 LUT.

| Block | LUT | Share |
|---|---|---|
| Keccak sponge (`u_sp`) | 8,044 | 64 % |
| Key and ciphertext loaders | 1,070 | 9 % |
| Seed, G and H(ek) engines | 798 | 6 % |
| Multiply-accumulate | 557 | 4 % |
| Output encoders | 523 | 4 % |
| Decapsulation check | 432 | 3 % |
| NTT and transfer | 392 | 3 % |
| Matrix and noise samplers | 351 | 3 % |
| Polynomial memory, adder, top-level control | 368 | 3 % |

Keccak is by far the largest block, which is why sharing a single one mattered so much.

### Power (Vivado estimate)

0.574 W total on-chip: 0.450 W dynamic and 0.124 W static. This is a vectorless estimate with medium confidence, not a measurement.

### How the area came down

An early KeyGen-only build had **three** separate Keccak instances and used **25,339 LUT**.
The sequencer never ran two hashing engines at once, so they were changed to share one sponge.
The same KeyGen build then used **9,655 LUT**, with identical output.

## Design decisions

| Decision | Why | Cost |
|---|---|---|
| One engine at a time | simple control, every resource can be shared | engines sit idle, more clocks |
| One Keccak sponge | it is by far the largest block | no parallel hashing |
| One polynomial memory with slot numbers | every engine uses the same three read ports and one write port | port multiplexing in the top level |
| Byte-wide streams | easy to connect to a bus or UART | loading keys is 10 to 15 % of the time |
| Parameter set chosen at run time | one bitstream serves 512, 768 and 1024 | slightly more control logic |

## Debug journal

| Problem | How it was found | Fix |
|---|---|---|
| KeyGen used 25,339 LUT | hierarchy report showed three sponge instances | share one sponge; 9,655 LUT for the same build |
| `ra_data` used before it was declared in `mlkem.v` | compiling the clean repository copy with `xvlog` failed, although the Vivado project simulation had passed | move the declaration up; 240 vectors re-run |

## Verification

During development each block was tested against a Python reference model written from FIPS 203 (`ref/`).
The whole core is then run on the NIST ACVP sample vectors (`tb/tb_nist.v`):

| Test | Passed |
|---|---|
| KeyGen | 75 / 75 |
| Encaps | 75 / 75 |
| Decaps | 30 / 30 |
| Encapsulation key check | 30 / 30 |
| Decapsulation key check | 30 / 30 |

`tb/tb_cycles.v` also runs KeyGen → Encaps → Decaps round trips for all three sets and checks that a tampered `c` gives a different key.

## Screenshots

**NIST vectors on the hardware core (Vivado simulator)**

![tb_nist: 240 vectors pass](docs/sim_pass.png)

**Implementation results (Vivado design runs)**

![Vivado design runs](docs/design_runs.png)

**Placed and routed device**

![Routed design on Artix-7](docs/device.png)

**Power estimate**

![Vivado power estimate](docs/power.png)

## Interface of `mlkem`

| Signal | Width | Direction | Meaning |
|---|---|---|---|
| `clk`, `rst_n` | 1 | in | clock, active-low reset |
| `go` | 1 | in | start, when `busy` = 0 |
| `op` | 2 | in | 0 KeyGen, 1 Encaps, 2 Decaps |
| `k` | 8 | in | 2, 3 or 4 |
| `d`, `z`, `m` | 256 | in | random inputs and seeds, byte 0 at the top |
| `din_valid`, `din_data`, `din_ready` | 1, 8, 1 | in, in, out | `ek` for Encaps; `dk` then `c` for Decaps |
| `out_valid`, `out_data`, `out_last` | 1, 8, 1 | out | `dk` from KeyGen, or `c` from Encaps |
| `out_is_ek` | 1 | out | marks the bytes of `ek` inside `dk` |
| `key_k` | 256 | out | shared secret |
| `ek_bad`, `dk_bad` | 1 | out | the input key was refused |
| `busy` | 1 | out | working |

**The output stream has no back-pressure:** the receiver must accept one byte per clock.

| Parameter set | `k` | `ek` bytes | `dk` bytes | `c` bytes |
|---|---|---|---|---|
| ML-KEM-512 | 2 | 800 | 1,632 | 768 |
| ML-KEM-768 | 3 | 1,184 | 2,400 | 1,088 |
| ML-KEM-1024 | 4 | 1,568 | 3,168 | 1,568 |

## How to run

**Quick check, no vector files needed** (Icarus Verilog):

```sh
iverilog -g2012 -o cycles.vvp tb/tb_cycles.v rtl/*.v
vvp cycles.vvp
```

**NIST vectors** (Vivado):

1. Add `rtl/*.v` as design sources and `tb/*.v` as simulation sources.
2. The testbenches read from `C:/work/mlkem/golden/`. Change the path to your location.
3. Run `py tests/export_acvp_hw.py`, set `tb_nist` as top, then `run all`.

## Folders

| Folder | Contents |
|---|---|
| `rtl` | design sources |
| `tb` | testbenches |
| `ref` | Python reference model and test-file generators |
| `tests` | NIST vectors (from usnistgov/ACVP-Server) and scripts |
| `reports` | Vivado utilization and timing reports |
| `docs` | screenshots |

## Possible next steps

* AXI4-Lite / AXI-Stream wrapper with output back-pressure
* Run on a physical board
* Side-channel countermeasures and erasing secrets
* Faster NTT (two butterflies) and sampler overlap

## Limitations

* Not tested on a physical FPGA board.
* Passing ACVP sample vectors is **not** a NIST (CAVP/CMVP) certification.
* **Not hardened against side-channel or fault attacks.** Secrets are not erased after an operation.
* No bus wrapper (such as AXI) yet.
* `d`, `z` and `m` must come from an external, cryptographically secure random number generator.

## Author

**Sanuka**, digital design engineer and Software Engineering undergraduate, Sri Lanka.
GitHub: [@Sanuka-cmd-net](https://github.com/Sanuka-cmd-net)
Build with AI assistance help.
Commercial use requires a license. Contact: nethmirasanuak@gmail.com

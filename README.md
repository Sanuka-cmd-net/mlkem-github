# ML-KEM (FIPS 203) hardware core in Verilog

A compact FPGA core for ML-KEM, the NIST post-quantum key-encapsulation standard.
KeyGen, Encaps and Decaps for ML-KEM-512, 768 and 1024 run on one shared set of engines.

## Results

Artix-7 `xc7a200tsbv484-2L`, Vivado 2025.2, post-route, out-of-context, 100 MHz clock.

| Resource | Used |
|---|---|
| LUT | 12,525 |
| Flip-flop | 10,363 |
| Block RAM (36 Kb tiles) | 12 |
| DSP48E1 | 17 |
| Worst negative slack at 100 MHz | +0.363 ns (met) |

## Verification

All 240 NIST ACVP (FIPS 203) vectors used here pass in behavioral simulation of the RTL:

| Test | Passed |
|---|---|
| KeyGen | 75 / 75 |
| Encaps | 75 / 75 |
| Decaps | 30 / 30 |
| Encapsulation key check | 30 / 30 |
| Decapsulation key check | 30 / 30 |

## Architecture

* One Keccak sponge shared by seed expansion, matrix sampling, noise sampling and the hashes.
* One NTT / inverse NTT engine, one streaming multiply-accumulate unit, one polynomial adder.
* One polynomial memory, controlled by a single sequencer (`rtl/mlkem.v`, the top module).
* Decaps re-encrypts and compares every byte of the ciphertext without stopping early.
  A tampered ciphertext gives a different key (implicit rejection).

## Interface of `mlkem`

| Signal | Meaning |
|---|---|
| `go`, `op` | start; 0 = KeyGen, 1 = Encaps, 2 = Decaps |
| `k` | 2, 3 or 4 |
| `d`, `z`, `m` | 256-bit inputs, byte 0 at the top |
| `din_valid`, `din_data`, `din_ready` | input bytes: `ek` (Encaps), `dk` then `c` (Decaps) |
| `out_valid`, `out_data`, `out_last`, `out_is_ek` | output bytes: `dk` (KeyGen) or `c` (Encaps) |
| `key_k` | shared secret |
| `ek_bad`, `dk_bad` | the input key was refused |
| `busy` | high while working |

The output stream has no back-pressure: the receiver must accept one byte per clock.

## Folders

| Folder | Contents |
|---|---|
| `rtl` | design sources |
| `tb` | `tb_nist.v` (NIST vectors), `tb_mlkem.v` (end-to-end tests) |
| `ref` | Python reference model and test-file generators |
| `tests` | NIST vectors (from usnistgov/ACVP-Server) and scripts |
| `reports` | Vivado utilization and timing reports |

## How to run

1. Add `rtl/*.v` as design sources and `tb/*.v` as simulation sources in a Vivado project.
2. The testbenches read files from `C:/work/mlkem/golden/`. Change the paths to your location.
3. NIST vectors: `py tests\export_acvp_hw.py`, set `tb_nist` as top, then `run all`.
4. End-to-end test: run `py ref\export_keygen.py`, `py ref\export_encaps.py` and
   `py ref\export_decaps.py`, set `tb_mlkem` as top, then `run all`.

## Limitations

* Verified in simulation only; not yet tested on a physical FPGA board.
* Passing ACVP sample vectors is not a NIST (CAVP/CMVP) certification.
* Not hardened against power or fault attacks. Secrets are not erased after an operation.
* No bus wrapper (such as AXI) yet. The random inputs `d`, `z`, `m` must come from an external
  random number generator.

# export_basemul.py  -  make test files for the hardware basecase_mul unit
# One "pair multiply" of ML-KEM (FIPS 203 Alg. 12), everything mod 3329:
#     c0 = a0*b0 + a1*b1*gamma        c1 = a0*b1 + a1*b0
# gamma is one of the 128 constants  17^(2*BitRev7(i)+1) mod 3329.
# Tests: 256 edge combinations (a0,a1,b0,b1 from 0,1,1664,3328) + 30000 random = 30256.
# Also checks: building a whole polynomial from these pairs gives the same answer as
# multiply_ntts() in ntt_ref.py (the model that already passed the NIST vectors).
# Files in the golden folder (one hex number per line):
#   bm_a0.mem bm_a1.mem bm_b0.mem bm_b1.mem bm_g.mem bm_c0.mem bm_c1.mem
# Run from the project folder:   py ref\export_basemul.py

import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import ntt_ref as nr

Q = 3329
OUT = os.path.join(HERE, "..", "golden")
os.makedirs(OUT, exist_ok=True)
random.seed(29)

GAMMAS = [pow(17, 2 * nr.bitrev7(i) + 1, Q) for i in range(128)]


def basecase(a0, a1, b0, b1, g):
    return (a0 * b0 + a1 * b1 * g) % Q, (a0 * b1 + a1 * b0) % Q


rows = []
EDGE = (0, 1, 1664, 3328)
for a0 in EDGE:
    for a1 in EDGE:
        for b0 in EDGE:
            for b1 in EDGE:
                rows.append((a0, a1, b0, b1, random.choice(GAMMAS)))
for _ in range(30000):
    rows.append((random.randrange(Q), random.randrange(Q), random.randrange(Q),
                 random.randrange(Q), random.choice(GAMMAS)))

names = ("bm_a0.mem", "bm_a1.mem", "bm_b0.mem", "bm_b1.mem", "bm_g.mem", "bm_c0.mem", "bm_c1.mem")
files = [open(os.path.join(OUT, n), "w") for n in names]
for a0, a1, b0, b1, g in rows:
    c0, c1 = basecase(a0, a1, b0, b1, g)
    for f, v in zip(files, (a0, a1, b0, b1, g, c0, c1)):
        f.write("%03x\n" % v)
for f in files:
    f.close()

# cross-check against the whole-polynomial model
f = [random.randrange(Q) for _ in range(256)]
g = [random.randrange(Q) for _ in range(256)]
h = [0] * 256
for i in range(128):
    h[2 * i], h[2 * i + 1] = basecase(f[2 * i], f[2 * i + 1], g[2 * i], g[2 * i + 1], GAMMAS[i])
ok = (h == list(nr.multiply_ntts(f, g)))

print("tests  :", len(rows))
print("folder :", os.path.abspath(OUT))
print("gamma[0], gamma[1] =", GAMMAS[0], GAMMAS[1], "(17, 3312)")
print("whole-polynomial check against ntt_ref.multiply_ntts :", "OK" if ok else "MISMATCH")
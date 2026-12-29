# export_noise.py  -  make test numbers for the SHAKE256 + CBD noise sampler (shake256_cbd)
# One random 32-byte seed sigma. 8 polynomials  cbd( PRF(eta, sigma, N), eta ):
#   6 with eta = 2  (N = 0..5  : like s0,s1,s2,e0,e1,e2 of ML-KEM-768)
#   2 with eta = 3  (N = 0..1  : like ML-KEM-512)
# Files in the golden folder:
#   nz_sigma.mem  (32 lines, 2 hex digits: the bytes of sigma)
#   nz_a.mem      (8 * 256 = 2048 lines, 3 hex digits: the numbers)
# Run from the project folder:   py ref\export_noise.py

import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import sampler_ref as sr

OUT = os.path.join(HERE, "..", "golden")
os.makedirs(OUT, exist_ok=True)
random.seed(34)

sigma = bytes(random.randrange(256) for _ in range(32))
JOBS = [(2, 0), (2, 1), (2, 2), (2, 3), (2, 4), (2, 5), (3, 0), (3, 1)]   # (eta, N)

with open(os.path.join(OUT, "nz_sigma.mem"), "w") as f:
    for b in sigma:
        f.write("%02x\n" % b)

with open(os.path.join(OUT, "nz_a.mem"), "w") as f:
    for eta, n in JOBS:
        a = list(sr.cbd(sr.PRF(eta, sigma, n), eta))
        assert len(a) == 256 and all(0 <= v < 3329 for v in a)
        for v in a:
            f.write("%03x\n" % v)

print("polynomials :", len(JOBS))
print("folder      :", os.path.abspath(OUT))
print("sigma       :", sigma.hex())
first = list(sr.cbd(sr.PRF(2, sigma, 0), 2))
print("first 8 numbers of (eta=2, N=0):", first[:8])
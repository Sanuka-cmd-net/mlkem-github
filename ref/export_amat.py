# export_amat.py  -  make test numbers for storing sampler output in poly_mem
# Makes a random seed rho, then the 9 polynomials A[i][j] = sample_ntt(rho + bytes([j, i]))
# (the 3x3 matrix of ML-KEM-768). Polynomial A[i][j] goes to slot 3*i + j.
# File in the golden folder:   am_a.mem   (9 * 256 = 2304 lines, 3 hex digits each)
# Run from the project folder:   py ref\export_amat.py

import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import sampler_ref as sr

OUT = os.path.join(HERE, "..", "golden")
os.makedirs(OUT, exist_ok=True)
random.seed(32)

rho = bytes(random.randrange(256) for _ in range(32))
polys = []
for i in range(3):
    for j in range(3):
        a = list(sr.sample_ntt(rho + bytes([j, i])))
        assert len(a) == 256 and all(0 <= v < 3329 for v in a)
        polys.append(a)

with open(os.path.join(OUT, "am_a.mem"), "w") as f:
    for a in polys:
        for v in a:
            f.write("%03x\n" % v)

print("polynomials :", len(polys))
print("folder      :", os.path.abspath(OUT))
print("rho         :", rho.hex())
print("A[0][0][0:4] =", polys[0][:4])
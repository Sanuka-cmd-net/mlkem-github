# export_gseed.py  -  make test files for the hardware seed maker  (rho, sigma) = G(d || k)
# G is SHA3-512 (FIPS 203): the 64 output bytes are rho (first 32) and sigma (last 32).
# 20 tests: d = 32 bytes (all-zero, all-FF, then random), k = 2, 3, 4 in turn.
# Files in the golden folder:
#   gs_d.mem : 32 lines per test (2 hex digits)     the bytes of d
#   gs_k.mem : 1 line per test                      k
#   gs_o.mem : 64 lines per test (2 hex digits)     rho bytes then sigma bytes
# Run from the project folder:   py ref\export_gseed.py

import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import sampler_ref as sr

OUT = os.path.join(HERE, "..", "golden")
os.makedirs(OUT, exist_ok=True)
random.seed(35)

NT = 20
tests = []
for t in range(NT):
    k = 2 + (t % 3)
    if t == 0:
        d = bytes(32)
    elif t == 1:
        d = bytes([0xFF]) * 32
    else:
        d = bytes(random.randrange(256) for _ in range(32))
    out = bytes(sr.G(d + bytes([k])))
    assert len(out) == 64
    tests.append((d, k, out))

with open(os.path.join(OUT, "gs_d.mem"), "w") as fd, \
     open(os.path.join(OUT, "gs_k.mem"), "w") as fk, \
     open(os.path.join(OUT, "gs_o.mem"), "w") as fo:
    for d, k, out in tests:
        for b in d:
            fd.write("%02x\n" % b)
        fk.write("%x\n" % k)
        for b in out:
            fo.write("%02x\n" % b)

print("tests  :", NT)
print("folder :", os.path.abspath(OUT))
d, k, out = tests[0]
print("test 0 (d = 32 zero bytes, k = 2): rho starts with", out[:4].hex(), ", sigma starts with", out[32:36].hex())
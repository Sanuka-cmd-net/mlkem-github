# export_ntt.py  -  make test files for the complete NTT hardware
# 40 test polynomials (256 numbers each).  Output files in the golden folder,
# one 12-bit hex number per line (256 lines per polynomial):
#   ntt_in.mem   : the input polynomials
#   ntt_fwd.mem  : expected result of the forward NTT of each input
#   ntt_inv.mem  : expected result of the inverse NTT of each input
# The answers come from ntt_ref.py (the golden model, already checked by NIST).
# Run from the project folder:   py ref\export_ntt.py

import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from ntt_ref import Q, ntt, intt

OUT = os.path.join(HERE, "..", "golden")
os.makedirs(OUT, exist_ok=True)

polys = [
    [0] * 256,                                   # all zero
    [Q - 1] * 256,                               # all maximum
    [1] + [0] * 255,                             # one 1 at the start
    [0] * 255 + [Q - 1],                         # one big number at the end
    list(range(256)),                            # 0, 1, 2, ... 255
    [(i * 13 + 7) % Q for i in range(256)],      # a pattern
]
random.seed(2026)
for _ in range(30):                              # 30 random polynomials
    polys.append([random.randrange(Q) for _ in range(256)])
for _ in range(4):                               # 4 with only extreme numbers
    polys.append([random.choice([0, 1, Q - 2, Q - 1]) for _ in range(256)])


def write(name, rows):
    with open(os.path.join(OUT, name), "w") as f:
        for poly in rows:
            for c in poly:
                f.write("%03x\n" % c)


write("ntt_in.mem", polys)
write("ntt_fwd.mem", [ntt(p) for p in polys])
write("ntt_inv.mem", [intt(p) for p in polys])

print("polynomials written :", len(polys))
print("folder              :", os.path.abspath(OUT))
print("lines per file      :", len(polys) * 256)
print("ntt(poly 2) first 4 :", ntt(polys[2])[:4], "(a single 1 gives pairs (1, 0) everywhere)")
print("ntt(poly 4) first 4 :", ntt(polys[4])[:4])
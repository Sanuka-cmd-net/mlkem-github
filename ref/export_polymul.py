# export_polymul.py  -  make test files for the hardware poly_basemul_unit
# Multiplies two NTT-domain polynomials (256 numbers each) pair by pair:  h = multiply_ntts(f, g)
# 40 polynomial pairs: all-zero, all-3328 (maximum), and 38 random.
# Files in the golden folder (one hex number per line, 256 lines per polynomial):
#   pm_f.mem   pm_g.mem   pm_h.mem
# Run from the project folder:   py ref\export_polymul.py

import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import ntt_ref as nr

Q = 3329
NP = 40
OUT = os.path.join(HERE, "..", "golden")
os.makedirs(OUT, exist_ok=True)
random.seed(30)

pairs = [([0] * 256, [0] * 256), ([Q - 1] * 256, [Q - 1] * 256)]
for _ in range(NP - 2):
    pairs.append(([random.randrange(Q) for _ in range(256)],
                  [random.randrange(Q) for _ in range(256)]))

with open(os.path.join(OUT, "pm_f.mem"), "w") as ff, \
     open(os.path.join(OUT, "pm_g.mem"), "w") as fg, \
     open(os.path.join(OUT, "pm_h.mem"), "w") as fh:
    for f, g in pairs:
        h = list(nr.multiply_ntts(f, g))
        assert len(h) == 256
        for i in range(256):
            ff.write("%03x\n" % f[i])
            fg.write("%03x\n" % g[i])
            fh.write("%03x\n" % h[i])

print("polynomial pairs :", len(pairs))
print("folder           :", os.path.abspath(OUT))
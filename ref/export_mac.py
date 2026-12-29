# export_mac.py  -  make test files for the hardware poly_mac unit (multiply and add)
# For every test three polynomials a, b, c (NTT domain, 256 numbers each) are made, and
#   plain = multiply_ntts(a, b)                 (the product only)
#   mac   = poly_add(c, multiply_ntts(a, b))    (c + a*b)
# 12 tests: test 0 = everything 3328 (maximum), test 1 = everything 0, 10 random.
# Files in the golden folder (3 hex digits per line, 256 lines per test):
#   mc_a.mem  mc_b.mem  mc_c.mem  mc_p.mem (plain)  mc_m.mem (mac)
# Run from the project folder:   py ref\export_mac.py

import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import ntt_ref as nr

Q = 3329
NT = 12
OUT = os.path.join(HERE, "..", "golden")
os.makedirs(OUT, exist_ok=True)
random.seed(36)

tests = []
for t in range(NT):
    if t == 0:
        a = [Q - 1] * 256; b = [Q - 1] * 256; c = [Q - 1] * 256
    elif t == 1:
        a = [0] * 256; b = [0] * 256; c = [0] * 256
    else:
        a = [random.randrange(Q) for _ in range(256)]
        b = [random.randrange(Q) for _ in range(256)]
        c = [random.randrange(Q) for _ in range(256)]
    p = list(nr.multiply_ntts(a, b))
    m = list(nr.poly_add(c, p))
    tests.append((a, b, c, p, m))

for idx, name in enumerate(("mc_a.mem", "mc_b.mem", "mc_c.mem", "mc_p.mem", "mc_m.mem")):
    with open(os.path.join(OUT, name), "w") as f:
        for tst in tests:
            for v in tst[idx]:
                f.write("%03x\n" % v)

print("tests  :", NT)
print("folder :", os.path.abspath(OUT))
print("test 0: plain[0:2] =", tests[0][3][:2], " mac[0:2] =", tests[0][4][:2])
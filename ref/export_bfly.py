# export_bfly.py  -  make test vectors for the hardware NTT butterfly
# A butterfly takes two numbers a, b and a twiddle number zeta, and gives two
# new numbers.  It has 3 modes:
#   mode 0 = forward NTT        t  = zeta*b      a' = a + t        b' = a - t
#   mode 1 = inverse NTT        a' = a + b       b' = zeta*(b - a)
#   mode 2 = inverse, last step a' = 3303*(a+b)  b' = zeta*(b - a)   (3303 = 1/128 mod q)
# Output files in the golden folder, one hex number per line:
#   bfly_a.mem  bfly_b.mem  bfly_z.mem  bfly_m.mem  (inputs)
#   bfly_ya.mem bfly_yb.mem                          (expected outputs a', b')
# Run from the project folder:   py ref\export_bfly.py

import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from ntt_ref import Q, ZETAS

OUT = os.path.join(HERE, "..", "golden")
os.makedirs(OUT, exist_ok=True)


def butterfly(a, b, z, mode):
    """The correct answer, written straight from the formulas above."""
    if mode == 0:
        t = z * b % Q
        return (a + t) % Q, (a - t) % Q
    s = (a + b) % Q
    if mode == 2:
        s = s * 3303 % Q
    return s, z * (b - a) % Q


cases = []
edge = [0, 1, 2, 1664, Q - 2, Q - 1]

# 1) edge values for a and b, with 3 twiddles, in every mode  (36 * 3 * 3 = 324)
for mode in (0, 1, 2):
    for z in (1, 1729, Q - 1):
        for a in edge:
            for b in edge:
                cases.append((a, b, z, mode))

# 2) random cases; twiddles are the real ones used by ML-KEM
real_zetas = ZETAS[1:] + [3303 * ZETAS[1] % Q]
random.seed(2026)
while len(cases) < 4000:
    cases.append((random.randrange(Q), random.randrange(Q),
                  random.choice(real_zetas), random.choice((0, 1, 2))))


def write(name, values):
    with open(os.path.join(OUT, name), "w") as f:
        for v in values:
            f.write("%03x\n" % v)


results = [butterfly(*c) for c in cases]
write("bfly_a.mem", [c[0] for c in cases])
write("bfly_b.mem", [c[1] for c in cases])
write("bfly_z.mem", [c[2] for c in cases])
write("bfly_m.mem", [c[3] for c in cases])
write("bfly_ya.mem", [r[0] for r in results])
write("bfly_yb.mem", [r[1] for r in results])

print("cases written :", len(cases))
print("folder        :", os.path.abspath(OUT))
print("modes         : mode0 =", sum(1 for c in cases if c[3] == 0),
      " mode1 =", sum(1 for c in cases if c[3] == 1),
      " mode2 =", sum(1 for c in cases if c[3] == 2))
c, r = cases[-1], results[-1]
print("last case     : a =", c[0], " b =", c[1], " zeta =", c[2], " mode =", c[3],
      "->  a' =", r[0], " b' =", r[1])
# export_polyaddsub.py  -  make test files for the hardware poly_addsub unit
# add:  y = (a + b) mod 3329      sub:  y = (a - b) mod 3329
# Tests: all 36 pairs of the edge values (0, 1, 1664, 1665, 3327, 3328) plus 20000 random pairs,
# each pair tested with add AND sub  ->  (36 + 20000) * 2 = 40072 tests.
# Files in the golden folder (one hex number per line):
#   pas_op.mem  (0 = add, 1 = sub)   pas_a.mem   pas_b.mem   pas_y.mem
# Run from the project folder:   py ref\export_polyaddsub.py

import os
import random

HERE = os.path.dirname(os.path.abspath(__file__))
Q = 3329
OUT = os.path.join(HERE, "..", "golden")
os.makedirs(OUT, exist_ok=True)
random.seed(28)

EDGE = (0, 1, 1664, 1665, 3327, 3328)
pairs = [(a, b) for a in EDGE for b in EDGE]
pairs += [(random.randrange(Q), random.randrange(Q)) for _ in range(20000)]

rows = []
for a, b in pairs:
    rows.append((0, a, b, (a + b) % Q))
    rows.append((1, a, b, (a - b) % Q))

for name, idx, fmt in (("pas_op.mem", 0, "%x"), ("pas_a.mem", 1, "%03x"),
                       ("pas_b.mem", 2, "%03x"), ("pas_y.mem", 3, "%03x")):
    with open(os.path.join(OUT, name), "w") as f:
        for r in rows:
            f.write(fmt % r[idx] + "\n")

print("tests  :", len(rows))
print("folder :", os.path.abspath(OUT))
print("add 3328+1  =", (3328 + 1) % Q, "(0)")
print("sub 0-1     =", (0 - 1) % Q, "(3328)")
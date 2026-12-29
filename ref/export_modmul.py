# export_modmul.py  -  make test vectors for the hardware modular multiplier
# Output (in the golden folder), one 12-bit hex number per line:
#   modmul_x.mem  : first input  x
#   modmul_k.mem  : second input k
#   modmul_y.mem  : expected result  (x * k) mod 3329
# Run from the project folder:   py ref\export_modmul.py

import os
import random

Q = 3329
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "golden")
os.makedirs(OUT, exist_ok=True)

pairs = []

# 1) edge values: every combination of these 6 numbers (36 pairs)
edge = [0, 1, 2, 1664, Q - 2, Q - 1]
for x in edge:
    for k in edge:
        pairs.append((x, k))

# 2) sweep: every x from 0 to 3328 times (Q-1)   (3329 pairs)
for x in range(Q):
    pairs.append((x, Q - 1))

# 3) random pairs (fixed seed, so the file is always the same)
random.seed(2026)
while len(pairs) < 6000:
    pairs.append((random.randrange(Q), random.randrange(Q)))


def write(name, values):
    path = os.path.join(OUT, name)
    with open(path, "w") as f:
        for v in values:
            f.write("%03x\n" % v)
    return path


write("modmul_x.mem", [p[0] for p in pairs])
write("modmul_k.mem", [p[1] for p in pairs])
write("modmul_y.mem", [p[0] * p[1] % Q for p in pairs])

print("pairs written :", len(pairs))
print("folder        :", os.path.abspath(OUT))
print("first 3 lines : x =", pairs[0][0], " k =", pairs[0][1], " y =", pairs[0][0] * pairs[0][1] % Q)
print("last pair     : x =", pairs[-1][0], " k =", pairs[-1][1], " y =", pairs[-1][0] * pairs[-1][1] % Q)
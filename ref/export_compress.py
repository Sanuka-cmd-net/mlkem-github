# export_compress.py  -  make test files for the hardware Compress / Decompress units
# Compress_d keeps only d bits of a number x (0..3328);  Decompress_d turns d bits back into
# a number.  ML-KEM uses d = 1, 4, 5, 10, 11.  EVERY possible input is tested:
#   compress   : all x from 0 to 3328, for each d   -> 5 * 3329 = 16645 tests
#   decompress : all y from 0 to 2^d - 1, for each d -> 2 + 16 + 32 + 1024 + 2048 = 3122 tests
# The answers come from codec_ref.py (the model that already passed the NIST vectors).
# Files in the golden folder (one hex number per line):
#   cmp_d.mem cmp_x.mem cmp_y.mem      (compress tests)
#   dcp_d.mem dcp_y.mem dcp_x.mem      (decompress tests)
# Run from the project folder:   py ref\export_compress.py

import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import codec_ref as cr

Q = 3329
DS = (1, 4, 5, 10, 11)
OUT = os.path.join(HERE, "..", "golden")
os.makedirs(OUT, exist_ok=True)


def write(name, fmt, values):
    with open(os.path.join(OUT, name), "w") as f:
        for v in values:
            f.write(fmt % v + "\n")


cmp_rows = [(d, x, cr.compress([x], d)[0]) for d in DS for x in range(Q)]
dcp_rows = [(d, y, cr.decompress([y], d)[0]) for d in DS for y in range(1 << d)]

write("cmp_d.mem", "%x", [r[0] for r in cmp_rows])
write("cmp_x.mem", "%03x", [r[1] for r in cmp_rows])
write("cmp_y.mem", "%03x", [r[2] for r in cmp_rows])
write("dcp_d.mem", "%x", [r[0] for r in dcp_rows])
write("dcp_y.mem", "%03x", [r[1] for r in dcp_rows])
write("dcp_x.mem", "%03x", [r[2] for r in dcp_rows])

print("compress tests   :", len(cmp_rows))
print("decompress tests :", len(dcp_rows))
print("folder           :", os.path.abspath(OUT))
print("compress_1(832), compress_1(833)      =", cr.compress([832], 1)[0], cr.compress([833], 1)[0], "(0 and 1)")
print("compress_10(1000)                     =", cr.compress([1000], 10)[0])
print("decompress_10(307)                    =", cr.decompress([307], 10)[0])
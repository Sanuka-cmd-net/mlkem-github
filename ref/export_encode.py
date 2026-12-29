# export_encode.py  -  make test files for the hardware byte_encode unit
# ByteEncode_d packs 256 numbers of d bits each into 32*d bytes (FIPS 203 Alg. 5).
# d = 1, 4, 5, 10, 11, 12.  For each d: 20 polynomials (all-zero, all-maximum, 18 random).
# 6 d values * 20 = 120 polynomials.
# Files in the golden folder (one hex number per line):
#   enc_d.mem  : d of each polynomial                      (120 lines)
#   enc_f.mem  : 256 numbers per polynomial, 3 hex digits  (120*256 lines)
#   enc_b.mem  : expected bytes, padded with 00 to 384 per polynomial (120*384 lines)
# Run from the project folder:   py ref\export_encode.py

import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import codec_ref as cr

Q = 3329
DS = (1, 4, 5, 10, 11, 12)
OUT = os.path.join(HERE, "..", "golden")
os.makedirs(OUT, exist_ok=True)
random.seed(26)

polys = []
for d in DS:
    lim = (1 << d) if d < 12 else Q
    ps = [[0] * 256, [lim - 1] * 256]
    for _ in range(18):
        ps.append([random.randrange(lim) for _ in range(256)])
    for f in ps:
        b = bytes(cr.byte_encode(f, d))
        assert len(b) == 32 * d, "wrong byte count"
        assert list(cr.byte_decode(b, d)) == f, "decode does not give back the input"
        polys.append((d, f, b))

with open(os.path.join(OUT, "enc_d.mem"), "w") as fd, \
     open(os.path.join(OUT, "enc_f.mem"), "w") as ff, \
     open(os.path.join(OUT, "enc_b.mem"), "w") as fb:
    for d, f, b in polys:
        fd.write("%x\n" % d)
        for v in f:
            ff.write("%03x\n" % v)
        padded = b + bytes(384 - len(b))
        for v in padded:
            fb.write("%02x\n" % v)

print("polynomials :", len(polys))
print("folder      :", os.path.abspath(OUT))
print("byte_encode([1,2,0...], 4)[0]      =", cr.byte_encode([1, 2] + [0] * 254, 4)[0], "(33)")
print("byte_encode([3328,1,0...], 12)[:3] =", list(cr.byte_encode([3328, 1] + [0] * 254, 12)[:3]), "(0, 29, 0)")
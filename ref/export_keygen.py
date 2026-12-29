# export_keygen.py  -  make test files for the hardware keygen_core
# 4 tests: ML-KEM-512 (k=2), ML-KEM-768 (k=3, random d), ML-KEM-768 (k=3, d = all zero),
#          ML-KEM-1024 (k=4).
# The expected rho, s_hat and t_hat are taken from kpke_keygen() (the validated model):
#   ek = ByteEncode12(t_hat) || rho        dk = ByteEncode12(s_hat)
# Files in the golden folder:
#   kg_d.mem    32 lines per test (2 hex digits)         the bytes of d
#   kg_k.mem    1 line per test                          k
#   kg_rho.mem  32 lines per test (2 hex digits)         the bytes of rho
#   kg_s.mem    4*256 lines per test (3 hex digits)      s_hat[0..3] (unused ones = 0)
#   kg_t.mem    4*256 lines per test (3 hex digits)      t_hat[0..3] (unused ones = 0)
# Run from the project folder:   py ref\export_keygen.py

import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import kpke_ref as kr
from codec_ref import byte_decode

OUT = os.path.join(HERE, "..", "golden")
os.makedirs(OUT, exist_ok=True)
random.seed(38)

def rnd32():
    return bytes(random.randrange(256) for _ in range(32))

TESTS = [("ML-KEM-512", rnd32()), ("ML-KEM-768", rnd32()),
         ("ML-KEM-768", bytes(32)), ("ML-KEM-1024", rnd32())]

fd = open(os.path.join(OUT, "kg_d.mem"), "w")
fk = open(os.path.join(OUT, "kg_k.mem"), "w")
fr = open(os.path.join(OUT, "kg_rho.mem"), "w")
fs = open(os.path.join(OUT, "kg_s.mem"), "w")
ft = open(os.path.join(OUT, "kg_t.mem"), "w")

for name, d in TESTS:
    p = kr.PARAMS[name]
    k = p["k"]
    ek, dk = kr.kpke_keygen(d, p)
    rho = ek[384 * k:]
    s_hat = [list(byte_decode(dk[384 * j:384 * (j + 1)], 12)) for j in range(k)]
    t_hat = [list(byte_decode(ek[384 * i:384 * (i + 1)], 12)) for i in range(k)]
    assert len(rho) == 32 and all(len(x) == 256 for x in s_hat + t_hat)
    for b in d:
        fd.write("%02x\n" % b)
    fk.write("%x\n" % k)
    for b in rho:
        fr.write("%02x\n" % b)
    for j in range(4):
        for v in (s_hat[j] if j < k else [0] * 256):
            fs.write("%03x\n" % v)
    for i in range(4):
        for v in (t_hat[i] if i < k else [0] * 256):
            ft.write("%03x\n" % v)
for f in (fd, fk, fr, fs, ft):
    f.close()

print("tests  :", len(TESTS))
print("folder :", os.path.abspath(OUT))
print("test 1 (ML-KEM-768): rho =", kr.kpke_keygen(TESTS[1][1], kr.PARAMS["ML-KEM-768"])[0][-32:].hex())
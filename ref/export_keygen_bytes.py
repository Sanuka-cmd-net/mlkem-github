# export_keygen_bytes.py  -  make test files for keygen_out (the bytes of ek and dk)
# Reads d and k of the 4 tests from golden\kg_d.mem and golden\kg_k.mem (made by export_keygen.py),
# runs kpke_keygen() (the validated model) and writes the expected key bytes:
#   ko_ek.mem : 1568 lines per test (2 hex digits)   ek = ByteEncode12(t_hat) || rho, padded with 00
#   ko_dk.mem : 1536 lines per test (2 hex digits)   dk = ByteEncode12(s_hat), padded with 00
# (ek has 384*k+32 bytes: 800, 1184 or 1568;  dk has 384*k bytes: 768, 1152 or 1536)
# Run from the project folder:   py ref\export_keygen_bytes.py

import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import kpke_ref as kr

GOLD = os.path.join(HERE, "..", "golden")
NAMES = {2: "ML-KEM-512", 3: "ML-KEM-768", 4: "ML-KEM-1024"}


def read_hex_lines(name):
    with open(os.path.join(GOLD, name)) as f:
        return [int(x, 16) for x in f.read().split()]


dbytes = read_hex_lines("kg_d.mem")
ks = read_hex_lines("kg_k.mem")
NT = len(ks)
assert len(dbytes) == 32 * NT

with open(os.path.join(GOLD, "ko_ek.mem"), "w") as fe, \
     open(os.path.join(GOLD, "ko_dk.mem"), "w") as fk:
    for t in range(NT):
        d = bytes(dbytes[32 * t:32 * (t + 1)])
        p = kr.PARAMS[NAMES[ks[t]]]
        ek, dk = kr.kpke_keygen(d, p)
        assert len(ek) == 384 * ks[t] + 32 and len(dk) == 384 * ks[t]
        for b in ek.ljust(1568, b"\0"):
            fe.write("%02x\n" % b)
        for b in dk.ljust(1536, b"\0"):
            fk.write("%02x\n" % b)
        print("test", t, "k =", ks[t], " ek bytes:", len(ek), " dk bytes:", len(dk))

print("tests  :", NT)
print("folder :", os.path.abspath(GOLD))
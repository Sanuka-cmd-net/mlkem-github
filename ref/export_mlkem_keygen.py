# export_mlkem_keygen.py  -  expected dk of the full ML-KEM.KeyGen (uses the validated model)
# Run from the project folder:   py ref\export_mlkem_keygen.py
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import mlkem_ref as mr

GOLD = os.path.join(HERE, "..", "golden")
NAMES = {2: "ML-KEM-512", 3: "ML-KEM-768", 4: "ML-KEM-1024"}


def read_hex_lines(name):
    with open(os.path.join(GOLD, name)) as f:
        return [int(x, 16) for x in f.read().split()]


dbytes = read_hex_lines("kg_d.mem")
ks = read_hex_lines("kg_k.mem")

with open(os.path.join(GOLD, "mk_z.mem"), "w") as fz, \
     open(os.path.join(GOLD, "mk_dk.mem"), "w") as fk:
    for t, k in enumerate(ks):
        d = bytes(dbytes[32 * t:32 * (t + 1)])
        z = bytes((t * 32 + i + 100) & 255 for i in range(32))
        ek, dk = mr.keygen_internal(d, z, NAMES[k])
        assert len(dk) == 768 * k + 96
        for b in z:
            fz.write("%02x\n" % b)
        for b in dk.ljust(3168, b"\0"):
            fk.write("%02x\n" % b)
        print("test", t, "k =", k, " dk bytes:", len(dk))
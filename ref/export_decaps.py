# export_decaps.py  -  test files for Decaps, made with the validated model (mlkem_ref.py)
# Run from the project folder:   py ref\export_decaps.py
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


def write(f, data, size):
    for b in data.ljust(size, b"\0"):
        f.write("%02x\n" % b)


dbytes = read_hex_lines("kg_d.mem")
ks = read_hex_lines("kg_k.mem")

names = ("de_dk.mem", "de_c.mem", "de_k.mem", "de_kbad.mem")
files = [open(os.path.join(GOLD, n), "w") for n in names]
fdk, fc, fk, fb = files
for t, k in enumerate(ks):
    d = bytes(dbytes[32 * t:32 * (t + 1)])
    z = bytes((t * 32 + i + 100) & 255 for i in range(32))
    m = bytes((t * 37 + i * 3 + 11) & 255 for i in range(32))
    ek, dk = mr.keygen_internal(d, z, NAMES[k])
    K, c = mr.encaps_internal(ek, m, NAMES[k])
    assert mr.decaps_internal(dk, c, NAMES[k]) == K
    bad = bytearray(c)
    bad[5] ^= 1                                   # one bit changed
    Kbad = mr.decaps_internal(dk, bytes(bad), NAMES[k])
    assert Kbad != K
    write(fdk, dk, 3168)
    write(fc, c, 1568)
    write(fk, K, 32)
    write(fb, Kbad, 32)
    print("test", t, "k =", k, " dk:", len(dk), " c:", len(c))
for f in files:
    f.close()
# export_encaps.py  -  test files for Encaps, made with the validated model (mlkem_ref.py)
# Run from the project folder:   py ref\export_encaps.py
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

files = [open(os.path.join(GOLD, n), "w") for n in ("en_m.mem", "en_ek.mem", "en_k.mem", "en_c.mem")]
fm, fe, fk, fc = files
for t, k in enumerate(ks):
    d = bytes(dbytes[32 * t:32 * (t + 1)])
    z = bytes(32)
    m = bytes((t * 37 + i * 3 + 11) & 255 for i in range(32))
    ek, dk = mr.keygen_internal(d, z, NAMES[k])
    K, c = mr.encaps_internal(ek, m, NAMES[k])
    write(fm, m, 32)
    write(fe, ek, 1568)
    write(fk, K, 32)
    write(fc, c, 1568)
    print("test", t, "k =", k, " ek:", len(ek), " c:", len(c))
for f in files:
    f.close()
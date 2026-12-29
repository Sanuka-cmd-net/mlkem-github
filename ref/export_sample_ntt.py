# export_sample_ntt.py  -  make test files for the hardware SampleNTT (rejection sampler)
# SampleNTT reads random bytes 3 at a time, makes two 12-bit candidates from them,
# keeps a candidate only if it is smaller than 3329, and stops after 256 numbers.
# Each test = a 34-byte seed.  The input of the hardware is the SHAKE128 stream of that
# seed (first 840 bytes).  The answers come from the loop below, which is checked
# against sampler_ref.py (the NIST-checked model).
# Files in the golden folder:
#   ss_stream.mem : 840 bytes per test        (2 hex digits per line)
#   ss_coef.mem   : 256 numbers per test      (3 hex digits per line)
#   ss_used.mem   : how many input bytes the sampler uses (1 line per test, 4 digits)
# Run from the project folder:   py ref\export_sample_ntt.py

import hashlib
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import sampler_ref as sr

Q = 3329
OUT = os.path.join(HERE, "..", "golden")
os.makedirs(OUT, exist_ok=True)
STREAM = 840
NT = 40

random.seed(2026)
seeds = [bytes(34), bytes([0xFF]) * 34, bytes(32) + bytes([0, 1]), bytes(32) + bytes([1, 0])]
while len(seeds) < NT:
    seeds.append(bytes(random.randrange(256) for _ in range(34)))


def sample_with_count(stream):
    """Same rule as the hardware: 3 bytes -> candidates d1, d2; stop at 256 numbers."""
    coefs = []
    used = 0
    pos = 0
    while len(coefs) < 256:
        c0, c1, c2 = stream[pos], stream[pos + 1], stream[pos + 2]
        pos += 3
        used += 3
        d1 = c0 + 256 * (c1 % 16)
        d2 = c1 // 16 + 16 * c2
        for d in (d1, d2):
            if d < Q and len(coefs) < 256:
                coefs.append(d)
    return coefs, used


fs = open(os.path.join(OUT, "ss_stream.mem"), "w")
fc = open(os.path.join(OUT, "ss_coef.mem"), "w")
fu = open(os.path.join(OUT, "ss_used.mem"), "w")
used_list = []
for seed in seeds:
    stream = hashlib.shake_128(seed).digest(STREAM)
    coefs, used = sample_with_count(stream)
    assert coefs == sr.sample_ntt(seed), "disagrees with sampler_ref.py"
    for b in stream:
        fs.write("%02x\n" % b)
    for c in coefs:
        fc.write("%03x\n" % c)
    fu.write("%04x\n" % used)
    used_list.append(used)
fs.close(); fc.close(); fu.close()

print("tests written      :", len(seeds))
print("folder             :", os.path.abspath(OUT))
print("input bytes used   : smallest", min(used_list), " largest", max(used_list))
print("first test: first 4 numbers =", sr.sample_ntt(seeds[2])[:4], " (seed = zeros + [0, 1])")
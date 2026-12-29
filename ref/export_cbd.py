# export_cbd.py  -  make test files for the hardware CBD sampler (the "noise" maker)
# CBD turns random bytes into small numbers between -eta and +eta (stored mod 3329).
#   eta = 2 : every 4 bits  -> one number  (x = bit0 + bit1, y = bit2 + bit3, number = x - y)
#   eta = 3 : every 6 bits  -> one number  (x = bit0+bit1+bit2, y = bit3+bit4+bit5)
# Bits are taken from each byte starting with its lowest bit.
# Each test = eta + 64*eta random bytes (128 or 192 bytes) -> 256 numbers.
# Files in the golden folder:
#   cb_eta.mem : 0 = eta 2, 1 = eta 3          (1 line per test)
#   cb_in.mem  : 192 bytes per test, padded with 00   (2 hex digits per line)
#   cb_out.mem : 256 numbers per test                 (3 hex digits per line)
# Run from the project folder:   py ref\export_cbd.py

import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import sampler_ref as sr

Q = 3329
OUT = os.path.join(HERE, "..", "golden")
os.makedirs(OUT, exist_ok=True)

tests = []                                       # (eta, input bytes)
tests.append((2, bytes(128)))                    # all zero bits  -> all 0
tests.append((2, bytes([0xFF]) * 128))           # all one bits   -> all 0 (x = y)
tests.append((2, bytes([0x33]) * 128))           # x = 2, y = 0   -> all +2
tests.append((2, bytes([0xCC]) * 128))           # x = 0, y = 2   -> all -2
tests.append((3, bytes(192)))                    # all 0
tests.append((3, bytes([0xFF]) * 192))           # all 0
tests.append((3, bytes([0xC7, 0x71, 0x1C]) * 64))   # all +3
tests.append((3, bytes([0x38, 0x8E, 0xE3]) * 64))   # all -3
random.seed(2026)
while len(tests) < 40:                           # the rest: real PRF output, alternating eta
    eta = 2 if len(tests) % 2 == 0 else 3
    seed = bytes(random.randrange(256) for _ in range(32))
    tests.append((eta, sr.PRF(eta, seed, len(tests))))

feta = open(os.path.join(OUT, "cb_eta.mem"), "w")
fin = open(os.path.join(OUT, "cb_in.mem"), "w")
fout = open(os.path.join(OUT, "cb_out.mem"), "w")
for eta, data in tests:
    assert len(data) == 64 * eta
    coefs = sr.cbd(data, eta)
    feta.write("%x\n" % (eta - 2))
    for b in data.ljust(192, b"\0"):
        fin.write("%02x\n" % b)
    for c in coefs:
        fout.write("%03x\n" % c)
feta.close(); fin.close(); fout.close()

print("tests written :", len(tests), "(eta 2: %d, eta 3: %d)" %
      (sum(1 for t in tests if t[0] == 2), sum(1 for t in tests if t[0] == 3)))
print("folder        :", os.path.abspath(OUT))
print("test 2 (bytes 0x33, eta 2): first 3 numbers =", sr.cbd(tests[2][1], 2)[:3], "(all +2)")
print("test 3 (bytes 0xCC, eta 2): first 3 numbers =", sr.cbd(tests[3][1], 2)[:3], "(all -2 = 3327)")
print("test 6 (eta 3, +3 pattern): first 3 numbers =", sr.cbd(tests[6][1], 3)[:3])
print("test 7 (eta 3, -3 pattern): first 3 numbers =", sr.cbd(tests[7][1], 3)[:3], "(3326 = -3)")
# export_keccak_round.py  -  make test files for ONE Keccak round in hardware
# Each test = a 1600-bit state + a 64-bit round constant -> expected state after one round.
# The 1600-bit state is written as a 400-digit hex number, lane 0 (the lowest 64 bits) last.
# (lane i = bits 64*i .. 64*i+63, exactly the byte order of the 200-byte state)
# Files in the golden folder:
#   kround_in.mem   kround_rc.mem   kround_out.mem
# Run from the project folder:   py ref\export_keccak_round.py

import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from keccak_ref import RC, bytes_to_state, state_to_bytes, keccak_round

OUT = os.path.join(HERE, "..", "golden")
os.makedirs(OUT, exist_ok=True)

cases = []                                    # (state as 200 bytes, rc as number)
for i in range(24):                           # all-zero state, every round constant
    cases.append((bytes(200), RC[i]))
for i in range(24):                           # all-ones state, every round constant
    cases.append((bytes([0xFF]) * 200, RC[i]))
random.seed(2026)
while len(cases) < 200:                       # random states
    st = bytes(random.randrange(256) for _ in range(200))
    rc = RC[len(cases) % 24] if len(cases) % 2 else random.getrandbits(64)
    cases.append((st, rc))

fin = open(os.path.join(OUT, "kround_in.mem"), "w")
frc = open(os.path.join(OUT, "kround_rc.mem"), "w")
fout = open(os.path.join(OUT, "kround_out.mem"), "w")
for st, rc in cases:
    result = state_to_bytes(keccak_round(bytes_to_state(st), rc))
    fin.write("%0400x\n" % int.from_bytes(st, "little"))
    frc.write("%016x\n" % rc)
    fout.write("%0400x\n" % int.from_bytes(result, "little"))
fin.close(); frc.close(); fout.close()

print("cases written :", len(cases))
print("folder        :", os.path.abspath(OUT))
print("case 0 : round constant", "%016x" % cases[0][1], "(zero state)")
print("case 0 result, lane 0 (lowest 16 digits):",
      "%016x" % (int.from_bytes(state_to_bytes(keccak_round(bytes_to_state(cases[0][0]), cases[0][1])), "little") & ((1 << 64) - 1)))
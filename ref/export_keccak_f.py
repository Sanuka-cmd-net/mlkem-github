# export_keccak_f.py  -  make test files for the full 24-round Keccak-f[1600] in hardware
# Each test = a 1600-bit state -> expected state after all 24 rounds.
# (400-digit hex numbers, lane 0 = the lowest 64 bits, same as export_keccak_round.py)
# Files in the golden folder:   kf_in.mem   kf_out.mem
# Run from the project folder:   py ref\export_keccak_f.py

import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from keccak_ref import bytes_to_state, state_to_bytes, keccak_f

OUT = os.path.join(HERE, "..", "golden")
os.makedirs(OUT, exist_ok=True)

states = [bytes(200), bytes([0xFF]) * 200, bytes(range(200))]
random.seed(2026)
while len(states) < 40:
    states.append(bytes(random.randrange(256) for _ in range(200)))

fin = open(os.path.join(OUT, "kf_in.mem"), "w")
fout = open(os.path.join(OUT, "kf_out.mem"), "w")
for st in states:
    result = state_to_bytes(keccak_f(bytes_to_state(st)))
    fin.write("%0400x\n" % int.from_bytes(st, "little"))
    fout.write("%0400x\n" % int.from_bytes(result, "little"))
fin.close()
fout.close()

zero_out = state_to_bytes(keccak_f(bytes_to_state(bytes(200))))
print("states written :", len(states))
print("folder         :", os.path.abspath(OUT))
print("zero state after 24 rounds, lane 0 :", "%016X" % int.from_bytes(zero_out[:8], "little"),
      "(must be F1258F7940E1DDE7)")
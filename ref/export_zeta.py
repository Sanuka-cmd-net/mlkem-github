# export_zeta.py  -  make the test file for the hardware twiddle table (ROM)
# The NTT needs 128 fixed numbers (ZETAS).  The hardware keeps them in a table.
# Entry 0 is not used by the normal NTT, so we use it for one special number:
#     3303 * ZETAS[1] mod 3329     (used by the last step of the inverse NTT)
# Output (in the golden folder):  zeta_rom.mem   (128 lines, one 12-bit hex number each)
# Run from the project folder:   py ref\export_zeta.py

import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from ntt_ref import Q, ZETAS

OUT = os.path.join(HERE, "..", "golden")
os.makedirs(OUT, exist_ok=True)

table = list(ZETAS)
table[0] = 3303 * ZETAS[1] % Q

with open(os.path.join(OUT, "zeta_rom.mem"), "w") as f:
    for v in table:
        f.write("%03x\n" % v)

print("entries written :", len(table))
print("folder          :", os.path.abspath(OUT))
print("entry 0 (special) =", table[0])
print("entries 1..4      =", table[1:5])
print("entry 127         =", table[127])
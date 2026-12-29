# export_addr.py  -  make test files for the hardware address generator
#
# The NTT does 7 stages of 128 butterflies.  For each butterfly the hardware must
# work out (from: inv, stage s, butterfly number p):
#     addr_a, addr_b : which two of the 256 coefficients to use
#     zidx           : which entry of the zeta table to use
#     scale          : 1 only in the last stage of the inverse NTT
# The correct answers are taken from the loops of the Python NTT (ntt_ref.py):
#     forward : distance 128, 64, ... 2   (stage s = 7 down to 1), zeta numbers 1, 2, 3, ...
#     inverse : distance 2, 4, ... 128    (stage s = 1 up to 7),   zeta numbers 127, 126, ...
# Hardware rule for the last inverse stage: use table entry 0 (= 3303 * zeta[1]) and scale = 1.
#
# Output files in the golden folder (one number per line, hex):
#   addr_in.mem   : {inv(1 bit), s(3 bits), p(7 bits)}  = 11 bits
#   addr_a.mem  addr_b.mem  addr_z.mem  addr_sc.mem
# Run from the project folder:   py ref\export_addr.py

import os

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "golden")
os.makedirs(OUT, exist_ok=True)

rows = []      # each row: (inv, s, p, addr_a, addr_b, zidx, scale)

# ---- forward NTT: distance 128, 64, ... 2  (same loops as ntt() in ntt_ref.py)
i = 1
length = 128
while length >= 2:
    s = length.bit_length() - 1              # length = 2^s
    p = 0                                    # butterfly number inside the stage
    for start in range(0, 256, 2 * length):
        z = i
        i += 1
        for j in range(start, start + length):
            rows.append((0, s, p, j, j + length, z, 0))
            p += 1
    length //= 2

# ---- inverse NTT: distance 2, 4, ... 128  (same loops as intt() in ntt_ref.py)
i = 127
length = 2
while length <= 128:
    s = length.bit_length() - 1
    p = 0
    for start in range(0, 256, 2 * length):
        z = i
        i -= 1
        scale = 1 if length == 128 else 0    # last stage of the inverse NTT
        if scale:
            z = 0                            # hardware uses table entry 0 there
        for j in range(start, start + length):
            rows.append((1, s, p, j, j + length, z, scale))
            p += 1
    length *= 2


def write(name, fmt, values):
    with open(os.path.join(OUT, name), "w") as f:
        for v in values:
            f.write(fmt % v + "\n")


write("addr_in.mem", "%03x", [(r[0] << 10) | (r[1] << 7) | r[2] for r in rows])
write("addr_a.mem",  "%02x", [r[3] for r in rows])
write("addr_b.mem",  "%02x", [r[4] for r in rows])
write("addr_z.mem",  "%02x", [r[5] for r in rows])
write("addr_sc.mem", "%x",   [r[6] for r in rows])

print("butterflies written :", len(rows), "(forward 896 + inverse 896)")
print("folder              :", os.path.abspath(OUT))
print("first forward  :", rows[0])
print("last forward   :", rows[895])
print("first inverse  :", rows[896])
print("last inverse   :", rows[-1])
print("(each row = inv, s, p, addr_a, addr_b, zidx, scale)")
# keccak_ref.py  -  Keccak-f[1600] and SHA3 / SHAKE, the hash engine of ML-KEM
# (FIPS 202).  The Verilog hardware will later be checked against this file.
#
# The Keccak "state" is 25 numbers of 64 bits (called lanes), 1600 bits in all.
# Lane number i sits at x = i % 5, y = i // 5.
# One round has 5 steps: theta, rho, pi, chi, iota.  The full permutation is 24 rounds.

MASK = (1 << 64) - 1


def rol(x, n):
    """Rotate a 64-bit number left by n bits."""
    n %= 64
    return ((x << n) | (x >> (64 - n))) & MASK if n else x


# ---------------------------------------------------------- constants
def _make_round_constants():
    """The 24 round constants, made with the small shift register from FIPS 202."""
    rcs = []
    state = 1
    for _ in range(24):
        rc = 0
        for j in range(7):
            if state & 1:
                rc |= 1 << ((1 << j) - 1)        # bit positions 0, 1, 3, 7, 15, 31, 63
            state = ((state << 1) ^ 0x71) & 0xFF if state & 0x80 else (state << 1) & 0xFF
        rcs.append(rc)
    return rcs


def _make_rotation_offsets():
    """How far each lane is rotated in the rho step: RHO[x][y]."""
    rho = [[0] * 5 for _ in range(5)]
    x, y = 1, 0
    for t in range(24):
        rho[x][y] = ((t + 1) * (t + 2) // 2) % 64
        x, y = y, (2 * x + 3 * y) % 5
    return rho


RC = _make_round_constants()
RHO = _make_rotation_offsets()


# ---------------------------------------------------------- one round, step by step
def theta(A):
    C = [A[x][0] ^ A[x][1] ^ A[x][2] ^ A[x][3] ^ A[x][4] for x in range(5)]
    D = [C[(x - 1) % 5] ^ rol(C[(x + 1) % 5], 1) for x in range(5)]
    return [[A[x][y] ^ D[x] for y in range(5)] for x in range(5)]


def rho_pi(A):
    B = [[0] * 5 for _ in range(5)]
    for x in range(5):
        for y in range(5):
            B[y][(2 * x + 3 * y) % 5] = rol(A[x][y], RHO[x][y])
    return B


def chi(B):
    return [[B[x][y] ^ ((~B[(x + 1) % 5][y]) & B[(x + 2) % 5][y]) & MASK
             for y in range(5)] for x in range(5)]


def iota(A, rc):
    A = [row[:] for row in A]
    A[0][0] ^= rc
    return A


def keccak_round(A, rc):
    """One full round on a 5x5 table of lanes A[x][y]."""
    return iota(chi(rho_pi(theta(A))), rc)


def keccak_f(A):
    """The 24-round permutation."""
    for r in range(24):
        A = keccak_round(A, RC[r])
    return A


# ---------------------------------------------------------- bytes <-> state
def bytes_to_state(data):
    """200 bytes -> 5x5 lanes (each lane = 8 bytes, lowest byte first)."""
    A = [[0] * 5 for _ in range(5)]
    for i in range(25):
        A[i % 5][i // 5] = int.from_bytes(data[8 * i:8 * i + 8], "little")
    return A


def state_to_bytes(A):
    return b"".join(A[i % 5][i // 5].to_bytes(8, "little") for i in range(25))


# ---------------------------------------------------------- sponge (SHA3 / SHAKE)
def sponge(rate, suffix, msg, outlen):
    """rate = block size in bytes, suffix = 0x06 for SHA3 or 0x1F for SHAKE."""
    padded = bytearray(msg)
    padded.append(suffix)
    while len(padded) % rate:
        padded.append(0)
    padded[-1] |= 0x80

    state = bytes(200)
    for pos in range(0, len(padded), rate):               # absorb
        block = bytes(padded[pos:pos + rate]) + bytes(200 - rate)
        mixed = bytes(a ^ b for a, b in zip(state, block))
        state = state_to_bytes(keccak_f(bytes_to_state(mixed)))

    out = b""                                             # squeeze
    while True:
        out += state[:rate]
        if len(out) >= outlen:
            return out[:outlen]
        state = state_to_bytes(keccak_f(bytes_to_state(state)))


def sha3_256(m):          return sponge(136, 0x06, m, 32)
def sha3_512(m):          return sponge(72, 0x06, m, 64)
def shake128(m, n):       return sponge(168, 0x1F, m, n)
def shake256(m, n):       return sponge(136, 0x1F, m, n)


# ---------------------------------------------------------------- self test
if __name__ == "__main__":
    import hashlib

    print("1) constants")
    print("   RC[0] =", hex(RC[0]), " RC[1] =", hex(RC[1]), " RC[23] =", hex(RC[23]))
    print("   (must be 0x1  0x8082  0x8000000080008008)")
    print("   RHO first row  [x][0] :", [RHO[x][0] for x in range(5)], "(must be [0, 1, 62, 28, 27])")

    print("2) permutation of the all-zero state, first lane")
    z = keccak_f(bytes_to_state(bytes(200)))
    print("   ", format(z[0][0], "016X"), "(must be F1258F7940E1DDE7)")

    print("3) against Python's hashlib")
    msgs = [b"", b"abc", bytes(range(200)), bytes(1000)]
    msgs += [bytes([i % 251 for i in range(n)]) for n in (71, 72, 73, 135, 136, 137, 167, 168, 169)]
    tests = fails = 0
    for m in msgs:
        for name, ours, ref in (
            ("SHA3-256", sha3_256(m), hashlib.sha3_256(m).digest()),
            ("SHA3-512", sha3_512(m), hashlib.sha3_512(m).digest()),
            ("SHAKE128", shake128(m, 500), hashlib.shake_128(m).digest(500)),
            ("SHAKE256", shake256(m, 500), hashlib.shake_256(m).digest(500)),
        ):
            tests += 1
            if ours != ref:
                fails += 1
                print("   FAIL:", name, "message length", len(m))
    print("   ", tests - fails, "/", tests, "match")
    print()
    print("ALL PASS" if fails == 0 else "SOME FAILED")
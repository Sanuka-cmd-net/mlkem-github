# sampler_ref.py  -  hash helpers and the two "random number makers" of ML-KEM
# (FIPS 203).  Everything here is deterministic: the same seed always gives the
# same numbers.  That is why hardware can be checked against this file.

import hashlib

Q = 3329
N = 256


# ------------------------------------------------------------ hash helpers
def H(data):
    """H = SHA3-256   (32 bytes out)"""
    return hashlib.sha3_256(data).digest()


def G(data):
    """G = SHA3-512   (64 bytes out)"""
    return hashlib.sha3_512(data).digest()


def J(data):
    """J = SHAKE256, 32 bytes out"""
    return hashlib.shake_256(data).digest(32)


def PRF(eta, s, b):
    """PRF_eta(s, b) = SHAKE256(s || b), 64*eta bytes out.
    s = 32-byte seed, b = one counter byte."""
    return hashlib.shake_256(s + bytes([b])).digest(64 * eta)


# ------------------------------------------------------------- SampleNTT
def sample_ntt(seed34):
    """SampleNTT (Algorithm 7).
    seed34 = 34 bytes (rho + two index bytes).  Makes 256 numbers, each < Q,
    by reading SHAKE128 output 3 bytes at a time (two 12-bit candidates per
    3 bytes) and throwing away every candidate that is >= Q."""
    nbytes = 840                       # usually enough; doubled if ever not
    while True:
        stream = hashlib.shake_128(seed34).digest(nbytes)
        a = []
        pos = 0
        while len(a) < N and pos + 3 <= len(stream):
            c0, c1, c2 = stream[pos], stream[pos + 1], stream[pos + 2]
            pos += 3
            d1 = c0 + 256 * (c1 % 16)
            d2 = c1 // 16 + 16 * c2
            if d1 < Q:
                a.append(d1)
            if d2 < Q and len(a) < N:
                a.append(d2)
        if len(a) == N:
            return a
        nbytes *= 2


# ------------------------------------------------------ SamplePolyCBD
def _bits_of(data):
    """bytes -> list of bits, lowest bit of each byte first."""
    out = []
    for byte in data:
        for k in range(8):
            out.append((byte >> k) & 1)
    return out


def cbd(data, eta):
    """SamplePolyCBD_eta (Algorithm 8): small "noise" numbers.
    data = 64*eta bytes.  Every coefficient is (sum of eta bits) minus
    (sum of eta other bits), so it lies between -eta and +eta (mod Q)."""
    b = _bits_of(data)
    f = []
    for i in range(N):
        x = sum(b[2 * i * eta + j] for j in range(eta))
        y = sum(b[2 * i * eta + eta + j] for j in range(eta))
        f.append((x - y) % Q)
    return f


# ---------------------------------------------------------------- self test
if __name__ == "__main__":
    print("1) hash functions against known answers (empty input)")
    print("   SHA3-256 :", H(b"").hex()[:16], "(must start a7ffc6f8bf1ed766)")
    print("   SHAKE256 :", hashlib.shake_256(b"").digest(8).hex(), "(must be 46b9dd2b0ba88d13)")
    print("   SHAKE128 :", hashlib.shake_128(b"").digest(8).hex(), "(must be 7f9c2ba4e88f827d)")
    print("   lengths  : G =", len(G(b"")), " J =", len(J(b"")),
          " PRF(2) =", len(PRF(2, bytes(32), 0)), " PRF(3) =", len(PRF(3, bytes(32), 0)),
          "(must be 64 32 128 192)")

    print("2) SampleNTT")
    seed = bytes(32) + bytes([0, 1])
    a = sample_ntt(seed)
    print("   count =", len(a), " all < Q:", all(0 <= v < Q for v in a))
    print("   first 6 numbers:", a[:6])
    print("   same seed -> same numbers:", sample_ntt(seed) == a)
    print("   other seed -> other numbers:", sample_ntt(bytes(32) + bytes([1, 0])) != a)

    print("3) CBD with simple inputs (eta = 2)")
    print("   all bytes 0x00 -> all zero      :", cbd(bytes([0x00]) * 128, 2) == [0] * N)
    print("   all bytes 0xFF -> all zero      :", cbd(bytes([0xFF]) * 128, 2) == [0] * N)
    print("   all bytes 0x33 -> all equal +2  :", cbd(bytes([0x33]) * 128, 2) == [2] * N)
    print("   all bytes 0xCC -> all equal -2  :", cbd(bytes([0xCC]) * 128, 2) == [Q - 2] * N)

    print("4) CBD on real PRF output, values must stay in -eta..+eta")
    for eta in (2, 3):
        f = cbd(PRF(eta, bytes(32), 0), eta)
        allowed = {v % Q for v in range(-eta, eta + 1)}
        print("   eta =", eta, " all values allowed:", all(v in allowed for v in f),
              " distinct values seen:", sorted(set(((v + eta) % Q) - eta if v <= eta else v - Q for v in f)))
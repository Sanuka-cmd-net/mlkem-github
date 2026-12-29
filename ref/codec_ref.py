# codec_ref.py  -  compress / decompress and byte encode / decode (FIPS 203)
# A polynomial is a list of 256 numbers. These functions squeeze it into bytes
# and back, so keys and ciphertexts can be sent as plain bytes.

Q = 3329
N = 256


def compress(x, d):
    """Compress_d (Eq. 4.7): keep only the d most important bits of each number.
    x is a list of 256 numbers in [0, Q).  Result numbers are in [0, 2^d)."""
    return [((v << d) + Q // 2) // Q % (1 << d) for v in x]


def decompress(y, d):
    """Decompress_d (Eq. 4.8): approximate inverse of compress."""
    return [(v * Q + (1 << (d - 1))) >> d for v in y]


def byte_encode(f, d):
    """ByteEncode_d (Algorithm 5): 256 numbers of d bits -> 32*d bytes.
    Bits are packed little-endian (lowest bit first)."""
    bits = []
    for v in f:
        for j in range(d):
            bits.append((v >> j) & 1)
    out = bytearray(len(bits) // 8)
    for i, b in enumerate(bits):
        out[i // 8] |= b << (i % 8)
    return bytes(out)


def byte_decode(data, d):
    """ByteDecode_d (Algorithm 6): 32*d bytes -> 256 numbers.
    For d = 12 every number is reduced mod Q."""
    bits = []
    for i in range(8 * len(data)):
        bits.append((data[i // 8] >> (i % 8)) & 1)
    m = Q if d == 12 else (1 << d)
    f = []
    for i in range(N):
        v = 0
        for j in range(d):
            v |= bits[i * d + j] << j
        f.append(v % m)
    return f


# ---------------------------------------------------------------- self test
if __name__ == "__main__":
    import random
    random.seed(5)

    print("1) compress with d=1 (threshold test)")
    got = compress([832, 833, 2496, 2497], 1)
    print("   compress([832, 833, 2496, 2497], 1) =", got, " (must be [0, 1, 1, 0])")

    print("2) encode then decode gives the same numbers back")
    for d in (1, 4, 5, 10, 11, 12):
        top = Q if d == 12 else (1 << d)
        f = [random.randrange(top) for _ in range(N)]
        data = byte_encode(f, d)
        ok = (byte_decode(data, d) == f) and (len(data) == 32 * d)
        print("   d =", d, " bytes =", len(data), " ", "OK" if ok else "FAIL")

    print("3) biggest error after compress then decompress")
    for d in (1, 4, 5, 10, 11):
        worst = 0
        for x in range(Q):
            y = decompress(compress([x] * N, d), d)[0]
            diff = min((y - x) % Q, (x - y) % Q)      # distance around the circle mod Q
            worst = max(worst, diff)
        bound = -(-Q // (1 << (d + 1)))               # ceil(Q / 2^(d+1))
        print("   d =", d, " biggest error =", worst, " allowed <=", bound,
              " ", "OK" if worst <= bound else "FAIL")
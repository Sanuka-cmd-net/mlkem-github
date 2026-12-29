# ntt_ref.py  -  NTT part of ML-KEM (FIPS 203), the "golden model"
# The Verilog hardware will later be checked against this file.

Q = 3329          # the prime number used by ML-KEM
N = 256           # polynomial length
ROOT = 17         # a 256-th root of unity mod Q


def bitrev7(i):
    """Reverse the 7 bits of i  (e.g. 1 -> 64)."""
    return int(format(i, "07b")[::-1], 2)


# ZETAS[i] = 17 ^ bitrev7(i) mod Q      (used by NTT and inverse NTT)
ZETAS = [pow(ROOT, bitrev7(i), Q) for i in range(128)]

# GAMMAS[i] = 17 ^ (2*bitrev7(i)+1) mod Q   (used when multiplying in NTT form)
GAMMAS = [pow(ROOT, 2 * bitrev7(i) + 1, Q) for i in range(128)]


def ntt(f):
    """Forward NTT (FIPS 203 Algorithm 9). Returns a new list."""
    f = list(f)
    i = 1
    length = 128
    while length >= 2:
        for start in range(0, N, 2 * length):
            zeta = ZETAS[i]
            i += 1
            for j in range(start, start + length):
                t = zeta * f[j + length] % Q
                f[j + length] = (f[j] - t) % Q
                f[j] = (f[j] + t) % Q
        length //= 2
    return f


def intt(f):
    """Inverse NTT (FIPS 203 Algorithm 10). Returns a new list."""
    f = list(f)
    i = 127
    length = 2
    while length <= 128:
        for start in range(0, N, 2 * length):
            zeta = ZETAS[i]
            i -= 1
            for j in range(start, start + length):
                t = f[j]
                f[j] = (t + f[j + length]) % Q
                f[j + length] = zeta * (f[j + length] - t) % Q
        length *= 2
    return [x * 3303 % Q for x in f]      # 3303 = 128^-1 mod Q


def multiply_ntts(f, g):
    """Multiply two polynomials that are already in NTT form (Algorithm 11)."""
    h = [0] * N
    for i in range(128):
        a0, a1 = f[2 * i], f[2 * i + 1]
        b0, b1 = g[2 * i], g[2 * i + 1]
        h[2 * i] = (a0 * b0 + a1 * b1 % Q * GAMMAS[i]) % Q
        h[2 * i + 1] = (a0 * b1 + a1 * b0) % Q
    return h


def poly_add(a, b):
    return [(x + y) % Q for x, y in zip(a, b)]


def poly_sub(a, b):
    return [(x - y) % Q for x, y in zip(a, b)]


# ---------------------------------------------------------------- self test
if __name__ == "__main__":
    import random

    print("1) basic numbers")
    print("   17^128 mod Q =", pow(17, 128, Q), "(must be", Q - 1, ")")
    print("   128 * 3303 mod Q =", 128 * 3303 % Q, "(must be 1)")
    print("   first 8 ZETAS =", ZETAS[:8])
    print("   (FIPS 203 Appendix A starts: 1, 1729, 2580, 3289, 2642, 630, 1897, 848)")

    print("2) NTT then inverse NTT gives the same polynomial back")
    random.seed(1)
    ok = True
    for _ in range(20):
        f = [random.randrange(Q) for _ in range(N)]
        ok = ok and (intt(ntt(f)) == f)
    print("   ", "OK" if ok else "FAIL")

    print("3) NTT multiplication equals slow schoolbook multiplication")
    ok = True
    for _ in range(5):
        a = [random.randrange(Q) for _ in range(N)]
        b = [random.randrange(Q) for _ in range(N)]
        c = [0] * N
        for i in range(N):
            for j in range(N):
                k = i + j
                if k < N:
                    c[k] = (c[k] + a[i] * b[j]) % Q
                else:
                    c[k - N] = (c[k - N] - a[i] * b[j]) % Q   # x^256 = -1
        ok = ok and (intt(multiply_ntts(ntt(a), ntt(b))) == c)
    print("   ", "OK" if ok else "FAIL")
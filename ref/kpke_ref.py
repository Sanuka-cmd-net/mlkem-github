# kpke_ref.py  -  K-PKE, the inner public-key encryption of ML-KEM (FIPS 203)
# ML-KEM is built on top of this.  It can encrypt a 32-byte message m, using
# 32 bytes of "randomness" r (so the same inputs always give the same output).

from ntt_ref import Q, N, ntt, intt, multiply_ntts, poly_add, poly_sub
from codec_ref import compress, decompress, byte_encode, byte_decode
from sampler_ref import G, PRF, sample_ntt, cbd

# The three security levels.  k = matrix size, eta1/eta2 = noise size,
# du/dv = how many bits ciphertext numbers are compressed to.
PARAMS = {
    "ML-KEM-512":  dict(k=2, eta1=3, eta2=2, du=10, dv=4),
    "ML-KEM-768":  dict(k=3, eta1=2, eta2=2, du=10, dv=4),
    "ML-KEM-1024": dict(k=4, eta1=2, eta2=2, du=11, dv=5),
}


def gen_matrix(rho, k):
    """The public k x k matrix A (already in NTT form), made from seed rho."""
    return [[sample_ntt(rho + bytes([j, i])) for j in range(k)] for i in range(k)]


def kpke_keygen(d, p):
    """K-PKE.KeyGen (Algorithm 13).  d = 32 random bytes.
    Returns (ek, dk): encryption key and decryption key (bytes)."""
    k = p["k"]
    rho_sigma = G(d + bytes([k]))
    rho, sigma = rho_sigma[:32], rho_sigma[32:]
    A = gen_matrix(rho, k)

    counter = 0
    s = []
    for _ in range(k):                                  # secret vector s
        s.append(cbd(PRF(p["eta1"], sigma, counter), p["eta1"]))
        counter += 1
    e = []
    for _ in range(k):                                  # noise vector e
        e.append(cbd(PRF(p["eta1"], sigma, counter), p["eta1"]))
        counter += 1

    s_hat = [ntt(x) for x in s]
    e_hat = [ntt(x) for x in e]

    t_hat = []                                          # t = A*s + e
    for i in range(k):
        acc = [0] * N
        for j in range(k):
            acc = poly_add(acc, multiply_ntts(A[i][j], s_hat[j]))
        t_hat.append(poly_add(acc, e_hat[i]))

    ek = b"".join(byte_encode(t, 12) for t in t_hat) + rho
    dk = b"".join(byte_encode(x, 12) for x in s_hat)
    return ek, dk


def kpke_encrypt(ek, m, r, p):
    """K-PKE.Encrypt (Algorithm 14).  m = 32-byte message, r = 32 random bytes.
    Returns the ciphertext (bytes)."""
    k, du, dv = p["k"], p["du"], p["dv"]
    t_hat = [byte_decode(ek[384 * i:384 * (i + 1)], 12) for i in range(k)]
    rho = ek[384 * k:]
    A = gen_matrix(rho, k)

    counter = 0
    y = []
    for _ in range(k):
        y.append(cbd(PRF(p["eta1"], r, counter), p["eta1"]))
        counter += 1
    e1 = []
    for _ in range(k):
        e1.append(cbd(PRF(p["eta2"], r, counter), p["eta2"]))
        counter += 1
    e2 = cbd(PRF(p["eta2"], r, counter), p["eta2"])

    y_hat = [ntt(x) for x in y]

    u = []                                              # u = A^T * y + e1
    for i in range(k):
        acc = [0] * N
        for j in range(k):
            acc = poly_add(acc, multiply_ntts(A[j][i], y_hat[j]))   # A transposed
        u.append(poly_add(intt(acc), e1[i]))

    mu = decompress(byte_decode(m, 1), 1)               # message as polynomial
    acc = [0] * N
    for j in range(k):
        acc = poly_add(acc, multiply_ntts(t_hat[j], y_hat[j]))
    v = poly_add(poly_add(intt(acc), e2), mu)           # v = t^T * y + e2 + mu

    c1 = b"".join(byte_encode(compress(x, du), du) for x in u)
    c2 = byte_encode(compress(v, dv), dv)
    return c1 + c2


def kpke_decrypt(dk, c, p):
    """K-PKE.Decrypt (Algorithm 15).  Returns the 32-byte message."""
    k, du, dv = p["k"], p["du"], p["dv"]
    c1, c2 = c[:32 * du * k], c[32 * du * k:]
    u = [decompress(byte_decode(c1[32 * du * i:32 * du * (i + 1)], du), du) for i in range(k)]
    v = decompress(byte_decode(c2, dv), dv)
    s_hat = [byte_decode(dk[384 * i:384 * (i + 1)], 12) for i in range(k)]

    acc = [0] * N
    for j in range(k):
        acc = poly_add(acc, multiply_ntts(s_hat[j], ntt(u[j])))
    w = poly_sub(v, intt(acc))                          # w = v - s^T * u
    return byte_encode(compress(w, 1), 1)


# ---------------------------------------------------------------- self test
if __name__ == "__main__":
    import random
    random.seed(7)
    sizes = {"ML-KEM-512": (800, 768, 768), "ML-KEM-768": (1184, 1152, 1088),
             "ML-KEM-1024": (1568, 1536, 1568)}

    for name, p in PARAMS.items():
        d = bytes(random.randrange(256) for _ in range(32))
        ek, dk = kpke_keygen(d, p)
        want_ek, want_dk, want_c = sizes[name]
        print(name)
        print("   key sizes   ek =", len(ek), "dk =", len(dk),
              " (must be", want_ek, want_dk, ")")

        ok_len = True
        ok_round = True
        for _ in range(20):
            m = bytes(random.randrange(256) for _ in range(32))
            r = bytes(random.randrange(256) for _ in range(32))
            c = kpke_encrypt(ek, m, r, p)
            ok_len = ok_len and (len(c) == want_c)
            ok_round = ok_round and (kpke_decrypt(dk, c, p) == m)
        print("   ciphertext size =", want_c, " all correct:", ok_len)
        print("   decrypt(encrypt(m)) == m for 20 random messages:", ok_round)

        m = bytes(32)
        r = bytes(32)
        same = kpke_encrypt(ek, m, r, p) == kpke_encrypt(ek, m, r, p)
        print("   same inputs -> same ciphertext:", same)
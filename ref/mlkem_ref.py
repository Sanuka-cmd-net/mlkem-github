# mlkem_ref.py  -  ML-KEM (FIPS 203): the full key-exchange scheme
# Built on K-PKE.  Three steps:
#   KeyGen : makes a key pair (ek = public, dk = secret)
#   Encaps : anyone with ek makes a shared secret K and a ciphertext c
#   Decaps : the owner of dk turns c back into the same shared secret K
# These are the "_internal" versions: the random bytes (d, z, m) are given
# as inputs, so the output is fully repeatable (needed for test vectors).

from sampler_ref import H, G, J
from kpke_ref import PARAMS, kpke_keygen, kpke_encrypt, kpke_decrypt


def keygen_internal(d, z, param_set):
    """ML-KEM.KeyGen_internal (Algorithm 16).  d, z = 32 bytes each.
    Returns (ek, dk)."""
    p = PARAMS[param_set]
    ek_pke, dk_pke = kpke_keygen(d, p)
    ek = ek_pke
    dk = dk_pke + ek + H(ek) + z          # secret key keeps ek, its hash and z
    return ek, dk


def encaps_internal(ek, m, param_set):
    """ML-KEM.Encaps_internal (Algorithm 17).  m = 32 bytes.
    Returns (K, c): shared secret (32 bytes) and ciphertext."""
    p = PARAMS[param_set]
    kr = G(m + H(ek))
    K, r = kr[:32], kr[32:]
    c = kpke_encrypt(ek, m, r, p)
    return K, c


def decaps_internal(dk, c, param_set):
    """ML-KEM.Decaps_internal (Algorithm 18).  Returns the shared secret K.
    If the ciphertext was changed, it returns a different, useless key
    (this is called implicit rejection) instead of an error.
    NOTE: this reference version is NOT constant-time."""
    p = PARAMS[param_set]
    k = p["k"]
    dk_pke = dk[:384 * k]
    ek = dk[384 * k:768 * k + 32]
    h = dk[768 * k + 32:768 * k + 64]
    z = dk[768 * k + 64:768 * k + 96]

    m2 = kpke_decrypt(dk_pke, c, p)
    kr = G(m2 + h)
    K2, r2 = kr[:32], kr[32:]
    K_bad = J(z + c)                       # fallback key if c is not valid
    c2 = kpke_encrypt(ek, m2, r2, p)       # re-encrypt and compare
    return K2 if c == c2 else K_bad


# ---------------------------------------------------------------- self test
if __name__ == "__main__":
    import random
    random.seed(11)
    sizes = {"ML-KEM-512": (800, 1632, 768), "ML-KEM-768": (1184, 2400, 1088),
             "ML-KEM-1024": (1568, 3168, 1568)}

    def rb():
        return bytes(random.randrange(256) for _ in range(32))

    for name in PARAMS:
        want_ek, want_dk, want_c = sizes[name]
        d, z = rb(), rb()
        ek, dk = keygen_internal(d, z, name)
        print(name)
        print("   sizes  ek =", len(ek), " dk =", len(dk),
              " (must be", want_ek, want_dk, ")")

        ok_same = True
        ok_size = True
        ok_reject = True
        ok_wrong = True
        for _ in range(10):
            m = rb()
            K, c = encaps_internal(ek, m, name)
            K_back = decaps_internal(dk, c, name)
            ok_same = ok_same and (K == K_back)
            ok_size = ok_size and (len(K) == 32) and (len(c) == want_c)

            bad = bytearray(c)
            bad[5] ^= 1                                   # change one bit
            K_bad = decaps_internal(dk, bytes(bad), name)
            ok_reject = ok_reject and (K_bad != K) and (K_bad == decaps_internal(dk, bytes(bad), name))

            ek2, dk2 = keygen_internal(rb(), rb(), name)   # a different person's key
            ok_wrong = ok_wrong and (decaps_internal(dk2, c, name) != K)

        print("   shared secret is 32 bytes, ciphertext size ok  :", ok_size)
        print("   Encaps then Decaps gives the same secret (x10)  :", ok_same)
        print("   changed ciphertext -> different secret (x10)    :", ok_reject)
        print("   wrong secret key -> different secret (x10)      :", ok_wrong)
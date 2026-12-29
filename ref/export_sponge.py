# export_sponge.py  -  make test files for the hardware sponge (SHA3-256/512, SHAKE128/256)
# Each test = mode + message + how many output bytes to read.
#   mode 0 = SHA3-256 (32 bytes out)   mode 1 = SHA3-512 (64 bytes out)
#   mode 2 = SHAKE128 (any length)     mode 3 = SHAKE256 (any length)
# Files in the golden folder (one hex number per line):
#   sp_mode.mem  sp_mlen.mem  sp_olen.mem   : one line per test
#   sp_msg.mem   sp_out.mem                 : 512 lines (bytes) per test, padded with 00
# The expected answers come from Python's hashlib (and are double-checked with keccak_ref.py).
# Run from the project folder:   py ref\export_sponge.py

import hashlib
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import keccak_ref as kr

OUT = os.path.join(HERE, "..", "golden")
os.makedirs(OUT, exist_ok=True)
MAXB = 512                                    # bytes reserved per test message / answer

random.seed(2026)
tests = []                                    # (mode, message bytes, output length)


def msg(n):
    return bytes(random.randrange(256) for _ in range(n))


# SHA3-256 (rate 136) and SHA3-512 (rate 72): lengths around the block size
for n in (0, 1, 2, 33, 34, 71, 72, 73, 135, 136, 137, 200, 272, 300):
    tests.append((0, msg(n), 32))
for n in (0, 1, 33, 34, 71, 72, 73, 135, 136, 144, 145, 300):
    tests.append((1, msg(n), 64))
# SHAKE128 (rate 168): the messages and lengths ML-KEM really uses and the block edges
for n, o in ((0, 32), (34, 504), (34, 168), (34, 169), (34, 336), (34, 500),
             (1, 100), (167, 64), (168, 64), (169, 64), (200, 500), (335, 168)):
    tests.append((2, msg(n), o))
# SHAKE256 (rate 136): PRF input is 33 bytes, outputs 128 or 192 bytes
for n, o in ((0, 32), (33, 128), (33, 192), (33, 136), (33, 137), (32, 32),
             (135, 64), (136, 64), (137, 64), (200, 400), (270, 272), (400, 500)):
    tests.append((3, msg(n), o))

hash_fns = {0: lambda m, o: hashlib.sha3_256(m).digest(),
            1: lambda m, o: hashlib.sha3_512(m).digest(),
            2: lambda m, o: hashlib.shake_128(m).digest(o),
            3: lambda m, o: hashlib.shake_256(m).digest(o)}
own_fns = {0: lambda m, o: kr.sha3_256(m), 1: lambda m, o: kr.sha3_512(m),
           2: lambda m, o: kr.shake128(m, o), 3: lambda m, o: kr.shake256(m, o)}

fmode = open(os.path.join(OUT, "sp_mode.mem"), "w")
fmlen = open(os.path.join(OUT, "sp_mlen.mem"), "w")
folen = open(os.path.join(OUT, "sp_olen.mem"), "w")
fmsg = open(os.path.join(OUT, "sp_msg.mem"), "w")
fout = open(os.path.join(OUT, "sp_out.mem"), "w")
total_out = 0
for mode, m, o in tests:
    expected = hash_fns[mode](m, o)
    assert own_fns[mode](m, o) == expected, "hashlib and keccak_ref disagree!"
    assert len(m) <= MAXB and len(expected) <= MAXB
    fmode.write("%x\n" % mode)
    fmlen.write("%04x\n" % len(m))
    folen.write("%04x\n" % len(expected))
    for b in m.ljust(MAXB, b"\0"):
        fmsg.write("%02x\n" % b)
    for b in expected.ljust(MAXB, b"\0"):
        fout.write("%02x\n" % b)
    total_out += len(expected)
for f in (fmode, fmlen, folen, fmsg, fout):
    f.close()

print("tests written    :", len(tests))
print("folder           :", os.path.abspath(OUT))
print("output bytes     :", total_out)
print("SHA3-256 of the empty message:", hashlib.sha3_256(b"").hexdigest()[:16], "...")
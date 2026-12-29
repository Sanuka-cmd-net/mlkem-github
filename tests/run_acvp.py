# run_acvp.py  -  check our Python ML-KEM against the official NIST test vectors
# (ACVP, FIPS 203).  Run from the project folder:   py tests\run_acvp.py

import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "ref"))
from mlkem_ref import keygen_internal, encaps_internal, decaps_internal

VEC = os.path.join(HERE, "vectors")


def load(prompt_file, expected_file):
    """Yield (group, test, expected_test) for every test in the NIST files."""
    prompt = json.load(open(os.path.join(VEC, prompt_file)))
    expected = json.load(open(os.path.join(VEC, expected_file)))
    exp = {}
    for g in expected["testGroups"]:
        exp[g["tgId"]] = {t["tcId"]: t for t in g["tests"]}
    for g in prompt["testGroups"]:
        for t in g["tests"]:
            yield g, t, exp[g["tgId"]][t["tcId"]]


def same(got_bytes, want_hex):
    return got_bytes.hex().upper() == want_hex.upper()


results = {}      # (name, parameter set) -> [passed, total]


def record(name, pset, ok):
    r = results.setdefault((name, pset), [0, 0])
    r[1] += 1
    if ok:
        r[0] += 1


# 1) KeyGen: from seeds d, z  ->  ek, dk
for g, t, e in load("keyGen_prompt.json", "keyGen_expected.json"):
    ek, dk = keygen_internal(bytes.fromhex(t["d"]), bytes.fromhex(t["z"]), g["parameterSet"])
    record("KeyGen", g["parameterSet"], same(ek, e["ek"]) and same(dk, e["dk"]))

# 2) Encaps and Decaps
for g, t, e in load("encdec_prompt.json", "encdec_expected.json"):
    if g["function"] == "encapsulation":
        K, c = encaps_internal(bytes.fromhex(t["ek"]), bytes.fromhex(t["m"]), g["parameterSet"])
        record("Encaps", g["parameterSet"], same(c, e["c"]) and same(K, e["k"]))
    elif g["function"] == "decapsulation":
        K = decaps_internal(bytes.fromhex(t["dk"]), bytes.fromhex(t["c"]), g["parameterSet"])
        record("Decaps", g["parameterSet"], same(K, e["k"]))

print("%-8s %-12s %s" % ("step", "parameters", "passed"))
all_ok = True
total = 0
for (name, pset), (p, n) in sorted(results.items()):
    print("%-8s %-12s %d / %d" % (name, pset, p, n))
    all_ok = all_ok and (p == n)
    total += n
print()
print(("ALL PASS" if all_ok else "SOME FAILED"), "-", total, "NIST vectors checked")
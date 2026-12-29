# export_acvp_hw.py  -  turns the official NIST (ACVP) JSON files into one memory file for tb_nist.v
# Run from the project folder:   py tests\export_acvp_hw.py
#
# One record per test:   op, k, flags, d(32), z(32), m(32), K(32), in_len(2), out_len(2), in, out
#   flags bit0 = key check test (only ek_bad / dk_bad is checked), bit1 = the key must be refused
# The list ends with the byte FF.
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
VEC = os.path.join(HERE, "vectors")
GOLD = os.path.join(HERE, "..", "golden")
KOF = {"ML-KEM-512": 2, "ML-KEM-768": 3, "ML-KEM-1024": 4}
CLEN = {2: 768, 3: 1088, 4: 1568}
Z32 = bytes(32)


def load(prompt_file, expected_file):
    prompt = json.load(open(os.path.join(VEC, prompt_file)))
    expected = json.load(open(os.path.join(VEC, expected_file)))
    exp = {}
    for g in expected["testGroups"]:
        exp[g["tgId"]] = {t["tcId"]: t for t in g["tests"]}
    for g in prompt["testGroups"]:
        for t in g["tests"]:
            yield g, t, exp[g["tgId"]][t["tcId"]]


hx = bytes.fromhex
image = bytearray()
count = {}
skipped = 0


def record(name, op, k, flags=0, d=Z32, z=Z32, m=Z32, key=Z32, data=b"", out=b""):
    image.extend([op, k, flags])
    for part in (d, z, m, key):
        assert len(part) == 32
        image.extend(part)
    image.extend(len(data).to_bytes(2, "big") + len(out).to_bytes(2, "big") + data + out)
    count[name] = count.get(name, 0) + 1


for g, t, e in load("keyGen_prompt.json", "keyGen_expected.json"):
    k = KOF[g["parameterSet"]]
    dk = hx(e["dk"])
    assert dk[384 * k:768 * k + 32] == hx(e["ek"])     # ek is inside dk
    record("KeyGen", 0, k, d=hx(t["d"]), z=hx(t["z"]), out=dk)

for g, t, e in load("encdec_prompt.json", "encdec_expected.json"):
    k = KOF[g["parameterSet"]]
    f = g["function"]
    if f == "encapsulation":
        record("Encaps", 1, k, m=hx(t["m"]), key=hx(e["k"]), data=hx(t["ek"]), out=hx(e["c"]))
    elif f == "decapsulation":
        record("Decaps", 2, k, key=hx(e["k"]), data=hx(t["dk"]) + hx(t["c"]))
    elif f in ("encapsulationKeyCheck", "decapsulationKeyCheck"):
        enc = f.startswith("enc")
        key = hx(t["ek" if enc else "dk"])
        if len(key) != (384 * k + 32 if enc else 768 * k + 96):
            skipped += 1                                # a wrong length cannot be sent to the core
            continue
        flags = 1 if e["testPassed"] else 3
        if enc:
            record("ek check", 1, k, flags, data=key)
        else:
            record("dk check", 2, k, flags, data=key + bytes(CLEN[k]))

image.append(0xFF)
assert len(image) <= 1 << 20
os.makedirs(GOLD, exist_ok=True)
with open(os.path.join(GOLD, "nist.mem"), "w") as f:
    f.write("".join("%02x\n" % b for b in image))
for name, n in count.items():
    print("%-9s %d tests" % (name, n))
print("skipped (wrong length):", skipped)
print("total:", sum(count.values()), "tests,", len(image), "bytes")

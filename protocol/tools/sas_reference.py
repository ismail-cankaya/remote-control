"""SAS ve taahhüt başvuru uygulaması (protocol/README.md §6).

Yalnız standart kütüphane. Kullanım:
  python protocol/tools/sas_reference.py --write   # vektörleri üretir
  python protocol/tools/sas_reference.py --check   # mevcut vektörleri doğrular
"""
import hashlib
import hmac
import json
import pathlib
import sys

VECTORS = pathlib.Path(__file__).resolve().parent.parent / "vectors" / "sas"


def commitment(na: bytes) -> bytes:
    return hashlib.sha256(b"rcontrol-commit-v1" + na).digest()


def sas(na: bytes, nc: bytes, fingerprint: bytes, client_id: str) -> str:
    mac = hmac.new(na + nc, b"rcontrol-sas-v1" + fingerprint + client_id.encode("utf-8"), hashlib.sha256).digest()
    return "%06d" % (int.from_bytes(mac[:4], "big") % 1_000_000)


def build(description, na_hex, nc_hex, fp_hex, client_id):
    na, nc, fp = bytes.fromhex(na_hex), bytes.fromhex(nc_hex), bytes.fromhex(fp_hex)
    assert len(na) == 32 and len(nc) == 32 and len(fp) == 32
    return {
        "description": description,
        "na": na_hex,
        "nc": nc_hex,
        "fingerprint": fp_hex,
        "clientId": client_id,
        "commitment": commitment(na).hex(),
        "sas": sas(na, nc, fp, client_id),
    }


def cases():
    na = bytes(range(32)).hex()
    nc = bytes(range(32, 64)).hex()
    fp = hashlib.sha256(b"rcontrol-test-certificate").hexdigest()
    out = {
        "basic": build("Temel SAS", na, nc, fp, "7f3c9a2e-0b1d-4c5e-9f8a-1a2b3c4d5e6f"),
        "unicode_client": build("UTF-8 clientId", na, nc, fp, "telefon-Çağrı-İş"),
    }
    for i in range(100000):
        cid = "client-%d" % i
        v = build("SAS baştaki sıfır ile (6 haneye doldurma)", na, nc, fp, cid)
        if v["sas"].startswith("0"):
            out["leading_zero"] = v
            break
    return out


def main(argv):
    if argv[1:] == ["--write"]:
        VECTORS.mkdir(parents=True, exist_ok=True)
        for name, v in cases().items():
            with open(VECTORS / (name + ".json"), "w", encoding="utf-8", newline="\n") as f:
                json.dump(v, f, ensure_ascii=False, indent=2)
                f.write("\n")
        return 0
    if argv[1:] == ["--check"]:
        files = sorted(VECTORS.glob("*.json"))
        ok = 0
        for f in files:
            v = json.loads(f.read_text(encoding="utf-8"))
            na, nc, fp = bytes.fromhex(v["na"]), bytes.fromhex(v["nc"]), bytes.fromhex(v["fingerprint"])
            if commitment(na).hex() == v["commitment"] and sas(na, nc, fp, v["clientId"]) == v["sas"]:
                ok += 1
            else:
                print("UYUŞMUYOR:", f.name)
        print("%d/%d OK" % (ok, len(files)))
        return 0 if ok == len(files) and files else 1
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))

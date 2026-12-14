#!/usr/bin/env python3
"""Verify the bundled Arabic Quran text and compare it with AlQuran Cloud.

Reproducible check for VERIFICATION.md. Standard library only.

What it does:
  1. Downloads the Tanzil Uthmani v1.1 text from tanzil.net using the
     exact export options of the bundled asset, and confirms the bundled
     file (assets/quran/tanzil-uthmani.txt) is byte-identical to it
     (SHA-256). Use --skip-download to only hash the bundled file.
  2. Downloads the AlQuran Cloud `quran-uthmani` edition (the source the
     app used before bundling) and compares all 6,236 ayahs against
     Tanzil: exact codepoint comparison first, then after normalizing
     known presentation/encoding variants (tatweel carriers, hamza and
     small-yeh encodings). Remaining differences are printed in full.

Usage: python3 tools/verify_quran_text.py [--skip-download]
"""
import hashlib
import json
import sys
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ASSET = ROOT / "assets" / "quran" / "tanzil-uthmani.txt"

# Tanzil export: Uthmani, txt-2 (surah|ayah|text), pause marks + sajdah
# signs + rub-el-hizb + superscript alefs + sequential tanween.
# (Tatweel-below-superscript-alef off, matching common mushaf rendering.)
TANZIL_URL = (
    "https://tanzil.net/pub/download/index.php"
    "?quranType=uthmani&outType=txt-2&marks=true&sajdah=true"
    "&rub=true&alef=true&stanween=true&agree=true"
)
API_URL = "https://api.alquran.cloud/v1/quran/quran-uthmani"
EXPECTED_SHA256 = (
    "b9027e22eb7e69d326f1eb7467fed8b7bc1eccbe1a894887ed2b3feb4ef5fc90"
)


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def parse_tanzil(text: str) -> dict:
    ayahs = {}
    for line in text.splitlines():
        if not line or line.startswith("#") or "|" not in line:
            continue
        surah, ayah, body = line.split("|", 2)
        ayahs[(int(surah), int(ayah))] = body
    return ayahs


def normalize(s: str) -> str:
    """Collapse presentation/encoding variants only (no letters removed):
    tatweel (U+0640) carriers, hamza-above (U+0654) vs standalone hamza
    (U+0621), small high yeh (U+06E7) vs small yeh (U+06E6)."""
    return (
        s.replace("\u0640", "")
        .replace("\u0654", "\u0621")
        .replace("\u06e7", "\u06e6")
    )


def main() -> int:
    bundled = ASSET.read_bytes()
    print(f"bundled asset : {ASSET.relative_to(ROOT)} ({len(bundled)} bytes)")
    print(f"bundled sha256: {sha256(bundled)}")
    print(f"expected      : {EXPECTED_SHA256}")
    if sha256(bundled) != EXPECTED_SHA256:
        print("FAIL: bundled asset hash differs from VERIFICATION.md")
        return 1

    tanzil = parse_tanzil(bundled.decode("utf-8"))
    surahs = {s for s, _ in tanzil}
    print(f"tanzil ayahs  : {len(tanzil)} in {len(surahs)} surahs")
    assert len(tanzil) == 6236 and len(surahs) == 114

    if "--skip-download" in sys.argv:
        print("(download checks skipped)")
        return 0

    print(f"\ndownloading Tanzil: {TANZIL_URL}")
    with urllib.request.urlopen(TANZIL_URL, timeout=60) as r:
        fresh = r.read()
    print(f"fresh sha256  : {sha256(fresh)}")
    print("byte-identical to bundled:", fresh == bundled)
    if fresh != bundled:
        print("FAIL: tanzil.net export differs from bundled asset "
              "(upstream update? re-verify before shipping)")
        return 1

    print(f"\ndownloading AlQuran Cloud: {API_URL}")
    with urllib.request.urlopen(API_URL, timeout=60) as r:
        api_raw = r.read()
    print(f"api json sha256: {sha256(api_raw)}")
    api = {}
    bom = 0
    for surah in json.loads(api_raw)["data"]["surahs"]:
        for ayah in surah["ayahs"]:
            text = ayah["text"]
            if text.startswith("\ufeff"):
                bom += 1
                text = text.lstrip("\ufeff")
            api[(surah["number"], ayah["numberInSurah"])] = text
    print(f"api ayahs     : {len(api)} (BOM-prefixed: {bom})")
    assert set(api) == set(tanzil), "ayah key sets differ"

    exact = sum(1 for k in tanzil if tanzil[k] == api[k])
    normed = sum(1 for k in tanzil if normalize(tanzil[k]) == normalize(api[k]))
    print(f"\nexact codepoint matches        : {exact}/6236")
    print(f"matches after variant normalize: {normed}/6236")
    print("\nremaining differences (full list):")
    for k in sorted(tanzil):
        if normalize(tanzil[k]) != normalize(api[k]):
            print(f"  {k[0]}:{k[1]}")
            print(f"    tanzil: {tanzil[k]}")
            print(f"    api   : {api[k]}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

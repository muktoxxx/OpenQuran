#!/usr/bin/env python3
"""Re-verify bundled Bengali translation against QuranEnc.com.

Downloads the official CSV for bengali_rwwad (Rowwad Translation
Center) and compares every ayah + footnote against
assets/quran/bengali-rwwad.json. See VERIFICATION.md for licence terms.
"""
import csv, hashlib, io, json, pathlib, urllib.request

CSV_URL = "https://quranenc.com/downloads/csv/bengali_rwwad_v1.1.4-csv.1.csv"
ASSET = pathlib.Path(__file__).parent.parent / "assets/quran/bengali-rwwad.json"

def main():
    req = urllib.request.Request(CSV_URL, headers={"User-Agent": "OpenQuran verify script"})
    raw = urllib.request.urlopen(req, timeout=60).read()
    print("CSV SHA-256:", hashlib.sha256(raw).hexdigest())
    rows = list(csv.reader(io.StringIO(raw.decode("utf-8-sig"))))
    data = rows[2:]
    asset = json.loads(ASSET.read_text(encoding="utf-8"))
    diffs = total = 0
    for r in data:
        s, a = int(r[1]), int(r[2])
        ayah = asset["surahs"][s - 1]["ayahs"][a - 1]
        total += 1
        if ayah["translation"] != r[3] or ayah["footnotes"] != r[4]:
            diffs += 1
            print("DIFF", s, a)
    print(f"{total} ayahs compared, {diffs} differences")
    assert total == 6236 and diffs == 0

if __name__ == "__main__":
    main()

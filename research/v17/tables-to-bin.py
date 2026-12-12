#!/usr/bin/env python3
"""Turn the JSON from extract-oem-i2c-tables.py into the three files /init feeds to i2cseq.

usage: tables-to-bin.py tables.json OUTDIR
Writes OUTDIR/amp_hiz.bin, amp_init.bin and mic_init.bin: one (register, value) byte pair per write,
in the order Lenovo's OEM app writes them. It stops if a table is missing, an entry isn't a pair or a
value doesn't fit a byte, and prints the counts to compare with docs/24 (11, 1666 and 46 writes).
"""
import json, os, sys

TABLES = {"AMPLIFIER_HIZ_STATE": "amp_hiz.bin", "AMP_INIT": "amp_init.bin", "MIC_ADC_INIT": "mic_init.bin"}

def main(src, out):
    t = json.load(open(src))
    os.makedirs(out, exist_ok=True)
    for name, fn in TABLES.items():
        if name not in t:
            sys.exit(f"{name} not in {src} (found: {', '.join(sorted(t))})")
        data = bytearray()
        for i, pair in enumerate(t[name]):
            if pair is None or len(pair) != 2 or not all(0 <= v <= 0xFF for v in pair):
                sys.exit(f"{name}[{i}] is not a (register, value) byte pair: {pair}")
            data += bytes(pair)
        open(os.path.join(out, fn), "wb").write(data)
        print(f"{fn}: {len(data) // 2} writes")

if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2])

#!/usr/bin/env python3
"""Repair the malformed Fiona ternary in lib/main.dart before compilation."""
from pathlib import Path

path = Path("lib/main.dart")
source = path.read_text(encoding="utf-8")
broken = "المزيد!'':"
fixed = "المزيد!' :"
count = source.count(broken)
if count == 0:
    if "المزيد!'':" in source:
        raise SystemExit("Unexpected malformed Fiona string remains")
    print("Dart syntax already repaired")
else:
    if count != 1:
        raise SystemExit(f"Expected one malformed Fiona string, found {count}")
    path.write_text(source.replace(broken, fixed), encoding="utf-8")
    print("Repaired malformed Fiona ternary")

#!/usr/bin/env python3
"""Makes App/<lang>.lproj/Localizable.strings from the game's translation table
(Packages/SimCore/Sources/SimCore/Resources/<lang>.json), for SwiftUI text written right in the views.

The JSON table is the one to edit: English on the left, the translation on the right. {0}, {1} are blanks
filled in by the game. Run this after changing it:  python3 scripts/make_localizable_strings.py tr
"""
import json, re, sys

lang = sys.argv[1] if len(sys.argv) > 1 else "tr"
table = json.load(open(f"Packages/SimCore/Sources/SimCore/Resources/{lang}.json"))

def esc(s):
    return s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")

lines = [f"/* Made from Packages/SimCore/Sources/SimCore/Resources/{lang}.json by scripts/make_localizable_strings.py. */"]
for k, v in sorted(table.items()):
    if re.search(r"\{\d+\}", k) or "%" in k:
        continue
    lines.append(f'"{esc(k)}" = "{esc(v)}";')
open(f"App/{lang}.lproj/Localizable.strings", "w").write("\n".join(lines) + "\n")
print(len(lines) - 1, "lines")

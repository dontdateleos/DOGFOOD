#!/usr/bin/env python3
"""Writes native/App/CutSymbolPaths.swift from tools/art/cut-symbols.json (the picked option of each).
To swap one, change its letter under "picks" and run: python3 tools/cut-symbols.py"""
import json, os
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
art = json.load(open(f"{root}/tools/art/cut-symbols.json"))
out = ["// Written by tools/cut-symbols.py from tools/art/cut-symbols.json. Do not edit by hand.",
       "extension CutSymbol {", "    /// Each symbol's outlines: rings split by \"|\", x y pairs, 100 × 100, even-odd.",
       "    static let outlines: [CutSymbol: String] = ["]
for k, letter in art["picks"].items():
    rings = [r.rstrip("Z").replace("L", " ") for r in art["options"][k][letter].split("M") if r]
    out.append(f'        .{k.lower()}: "{"|".join(rings)}",')
out += ["    ]", "}", ""]
open(f"{root}/native/App/CutSymbolPaths.swift", "w").write("\n".join(out))

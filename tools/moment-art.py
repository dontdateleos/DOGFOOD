#!/usr/bin/env python3
"""Writes native/App/MomentPaths.swift from tools/art/moments.json: each layer is drawn with a
rough, hand-cut edge (an SVG filter, in Chromium), then traced, so the app draws plain paths.
Needs Playwright and OpenCV. Run: python3 tools/moment-art.py"""
import json, os, subprocess, tempfile
import cv2
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
art = json.load(open(f"{root}/tools/art/moments.json"))["pictures"]
X, Y, W, H, S = -60, 380, 510, 540, 4      # the part of the screen drawn (it runs on under the edges), and the scale
NOISE = ('<filter id="cut" filterUnits="userSpaceOnUse" x="-120" y="320" width="630" height="680">'
         '<feTurbulence type="fractalNoise" baseFrequency=".012" numOctaves="2" seed="8" result="a"/>'
         '<feDisplacementMap in="SourceGraphic" in2="a" scale="16" xChannelSelector="R" yChannelSelector="G" result="w"/>'
         '<feTurbulence type="fractalNoise" baseFrequency=".03 .14" numOctaves="2" seed="5" result="n"/>'
         '<feDisplacementMap in="w" in2="n" scale="4" xChannelSelector="R" yChannelSelector="G"/></filter>')
SHOT = ("const{chromium}=require('playwright');(async()=>{const b=await chromium.launch();"
        "const p=await b.newPage({viewport:{width:%d,height:%d},deviceScaleFactor:%d});"
        "for(const f of process.argv.slice(1)){await p.goto('file://'+f);await p.screenshot({path:f+'.png'})}await b.close()})()" % (W, H, S))
out = ["// Written by tools/moment-art.py from tools/art/moments.json. Do not edit by hand.",
       "extension MomentArt {", "    /// Each picture's layers: rings split by \"|\", x y pairs on a 390 × 844 screen, even-odd.",
       "    static let outlines: [String: [String]] = ["]
with tempfile.TemporaryDirectory() as tmp:
    files = {}
    for k, pic in art.items():
        for i, layer in enumerate(pic["layers"]):
            f = files[k, i] = f"{tmp}/{k}{i}.html"
            open(f, "w").write(f'<body style="margin:0;background:#fff"><svg width="{W}" height="{H}" viewBox="{X} {Y} {W} {H}" style="display:block">'
                               f'{NOISE}<g filter="url(#cut)" style="color:#000"><g transform="{pic["transform"]}">{layer}</g></g></svg>')
    subprocess.run(["node", "-e", SHOT, *files.values()], check=True)
    for k, pic in art.items():
        out.append(f'        "{k}": [')
        for i in range(len(pic["layers"])):
            g = cv2.GaussianBlur(cv2.imread(files[k, i] + ".png", 0), (5, 5), 0)
            rings, _ = cv2.findContours((g < 128).astype("uint8"), cv2.RETR_CCOMP, cv2.CHAIN_APPROX_NONE)
            text = []
            for r in rings:
                if cv2.contourArea(r) < 60: continue
                r = cv2.approxPolyDP(r, 1.1, True)[:, 0]
                text.append(" ".join(f"{x / S + X:.1f} {y / S + Y:.1f}" for x, y in r))
            out.append(f'            "{"|".join(text)}",')
        out.append("        ],")
out += ["    ]", "}", ""]
open(f"{root}/native/App/MomentPaths.swift", "w").write("\n".join(out))

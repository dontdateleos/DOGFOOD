"""UPTEMPO as outlines: writes tools/art/uptempo-word.json, the launch lockup in one set of units.

    pip install fonttools brotli uharfbuzz
    python3 tools/uptempo-word.py

The lockup is the mark over the name, as the launch screen draws it (tools/build-launch.mjs). Every
copy of it draws from the JSON this writes: the launch images, the web app's launch curtain
(window.__curtain in index.html) and the Swift app's (native/App/CurtainArt.swift, which this
also writes). Outlines, not
the font, so neither app has to load it to show its own name.

Units: the lockup is W wide and LOCKUP['h'] tall (below). The mark's ink (the contour lines of
tools/art/uptempo-contours.json, 965.3 x 812.4 from (32.5, 62.8) in their 1024 box) fills the box `mark`,
centred over the name, its lines `stroke` wide in box units (the icon's are 34). The name is Archivo
ExtraBold at its narrowest, upright (wght 800, wdth 62; the owner's pick, 2026-12-24, the same lettering
as the website; Bold Italic before that, Unbounded 800 before that), set tight at SIZE and centred by its ink.
"""
import json, os, re
import io
import uharfbuzz as hb
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont
from fontTools.pens.boundsPen import BoundsPen
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
FONT = os.path.join(ROOT, 'tools/art/fonts/Archivo-var.woff2')
OUT = os.path.join(ROOT, 'tools/art/uptempo-word.json')
SWIFT = os.path.join(ROOT, 'native/App/CurtainArt.swift')

WORD = 'UPTEMPO'
SIZE = 262.0
TRACK = -0.027         # em between letters
CAP = round(SIZE * 0.686, 1)  # Archivo's cap height
INK = (965.3, 812.4)  # the mark's ink in its 1024 box (UptempoMark.inkBounds)
# The mark: stroked STROKE wide in its 1024 box (the icon's 34, a touch heavier here so
# the lines sit with the letters); GAP between its ink and the caps.
MARK_W = 585.5
STROKE = 46.0
GAP = 84.0
W = 1033.2
# The box fits the ink at the icon's 34; the heavier stroke's extra half-width sits inside the lockup.
PAD = round((STROKE - 34.0) / 2 * MARK_W / INK[0], 1)
MARK = {'x': round((W - MARK_W) / 2, 2), 'y': PAD, 'w': MARK_W, 'h': round(MARK_W * INK[1] / INK[0], 1)}
BASELINE = round(PAD + MARK['h'] + PAD + GAP + CAP, 1)
LOCKUP = {'w': W, 'h': round(BASELINE + 20, 1)}


class Rounded(SVGPathPen):
    def __init__(self, gs):
        super().__init__(gs, ntos=num)


def num(v):
    s = ('%.1f' % v).rstrip('0').rstrip('.')
    return '0' if s == '-0' else s


def web(letters):
    # The web curtain (window.__curtain in index.html) carries the same numbers and letters.
    html_path = os.path.join(ROOT, 'index.html')
    html = open(html_path).read()
    subs = [
        (r'const LW = [\d.]+, LH = [\d.]+;', f'const LW = {float(LOCKUP["w"])!r}, LH = {float(LOCKUP["h"])!r};'),
        (r'const MB = \[[^\]]*\];', 'const MB = [' + ', '.join(repr(float(MARK[k])) for k in 'xywh') + '];'),
        (r'const MS = [\d.]+;', f'const MS = {num(STROKE)};'),
        (r'const WORD = \[[^\]]*\];', 'const WORD = [' + ', '.join(json.dumps(d) for d in letters) + '];'),
    ]
    for pat, rep in subs:
        html, n = re.subn(pat, lambda _m: rep, html, count=1)
        if n != 1:
            raise SystemExit(f'index.html: no match for {pat}')
    with open(html_path, 'w') as fh:
        fh.write(html)


def main():
    f = instantiateVariableFont(TTFont(FONT), {'wght': 800, 'wdth': 62})
    f.flavor = None
    data = io.BytesIO(); f.save(data)
    # Shaped as a browser does, so the letters are kerned.
    font = hb.Font(hb.Face(data.getvalue()))
    buf = hb.Buffer(); buf.add_str(WORD); buf.guess_segment_properties()
    hb.shape(font, buf, {'kern': True, 'liga': False})
    gs, order = f.getGlyphSet(), f.getGlyphOrder()
    em = f['head'].unitsPerEm
    k, x, at = SIZE / em, 0.0, []
    for info, pos in zip(buf.glyph_infos, buf.glyph_positions):
        at.append((order[info.codepoint], x + pos.x_offset * k))
        x += (pos.x_advance + TRACK * em) * k
    lo, hi = 1e9, -1e9
    for g, gx in at:
        bp = BoundsPen(gs); gs[g].draw(bp)
        lo, hi = min(lo, gx + bp.bounds[0] * k), max(hi, gx + bp.bounds[2] * k)
    left = (W - (hi - lo)) / 2 - lo
    letters = []
    for g, gx in at:
        pen = Rounded(gs)
        gs[g].draw(TransformPen(pen, (k, 0, 0, -k, gx + left, BASELINE)))
        letters.append(pen.getCommands())
    out = {'w': LOCKUP['w'], 'h': LOCKUP['h'], 'mark': MARK, 'stroke': STROKE, 'size': SIZE, 'baseline': BASELINE,
           'letters': letters}
    with open(OUT, 'w') as fh:
        json.dump(out, fh, separators=(',', ':'))
        fh.write('\n')
    swift = ['import SwiftUI', 'import AppCore', '',
             '/* The launch curtain\'s name (window.__curtain in index.html): UPTEMPO, one path per letter (Archivo',
             f'   ExtraBold, narrow, upright), in the lockup\'s {num(LOCKUP["w"])} x {num(LOCKUP["h"])} units (LaunchMotion.lockupW, lockupH); the mark is',
             '   ContourMarkShape in LaunchMotion.markBox. Written by tools/uptempo-word.py from',
             '   tools/art/uptempo-word.json; do not edit by hand. */',
             'enum CurtainArt {',
             '    static let letters: [Path] = [']
    swift += [f'        "{d}"' + (',' if i < len(letters) - 1 else '') for i, d in enumerate(letters)]
    swift += ['    ].map(SVGPainter.pathData)', '}', '']
    with open(SWIFT, 'w') as fh:
        fh.write('\n'.join(swift))
    web(letters)
    print(f'{OUT} and {SWIFT}: {len(letters)} letters, {sum(map(len, letters))} chars of path')


if __name__ == '__main__':
    main()

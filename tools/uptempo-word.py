"""UPTEMPO as outlines: writes tools/art/uptempo-word.json, the launch lockup in one set of units.

    pip install fonttools brotli
    python3 tools/uptempo-word.py

The lockup is the mark over the name, as the launch screen draws it (tools/build-launch.mjs). Every
copy of it draws from the JSON this writes: the launch images, the web app's launch curtain
(window.__curtain in index.html) and the Swift app's (native/App/CurtainArt.swift, which this
also writes). Outlines, not
the font, so neither app has to load Unbounded to show its own name.

Units: the lockup is W wide and LOCKUP['h'] tall (below). The mark's ink (the contour lines of
tools/art/uptempo-contours.json, 965.3 x 812.4 from (32.5, 62.8) in their 1024 box) fills the box `mark`,
centred over the name, 1.7 times as tall as the old three-leaf mark was (2026-12-20), its lines `stroke`
wide in box units (the icon's are 34); the name is Unbounded 800 at 160 units (16 % of 1000), letter-spacing 0.01em, its
baseline at `baseline`. The letters' x are where Chromium set them (kerning included) when the
launch page was first drawn with the font, scaled to these units.
"""
import json, os, re
from fontTools.ttLib import TTFont
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
FONT = os.path.join(ROOT, 'tools/art/fonts/Unbounded-800.woff2')
OUT = os.path.join(ROOT, 'tools/art/uptempo-word.json')
SWIFT = os.path.join(ROOT, 'native/App/CurtainArt.swift')

WORD = 'UPTEMPO'
# The plain E with its baseline at 0 (y up the page is negative), placed at BASELINE below.
PLAIN_E = 'M417.4 -120H530.4V-90.2H454.4V-73.1H525.6V-46.9H454.4V-29.8H531.1V0H417.4Z'
SIZE = 160.0
CAP = 120.0          # Unbounded 800's cap height at SIZE
X = [0.0, 143.02, 276.12, 410.35, 540.43, 742.8, 876.4]
INK = (965.3, 812.4)  # the mark's ink in its 1024 box (UptempoMark.inkBounds)
# The mark (2026-12-20, second pass): 1.7 times the old three-leaf mark's height, so it holds its own
# over the heavy name; stroked STROKE wide in its 1024 box (the icon's 34, a touch heavier here so
# the lines sit with the letters); GAP between its ink and the caps.
MARK_W = 585.5
STROKE = 46.0
GAP = 90.0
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


def shift_e(m):
    # M x y and V y take the baseline; H x stays.
    if m.group(1) == 'M':
        return f'M{m.group(2)} {num(float(m.group(3)) + BASELINE)}'
    return f'V{num(float(m.group(2)) + BASELINE)}'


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
    f = TTFont(FONT)
    gs = f.getGlyphSet()
    cmap = f.getBestCmap()
    k = SIZE / f['head'].unitsPerEm
    letters = []
    for ch, x in zip(WORD, X):
        pen = Rounded(gs)
        gs[cmap[ord(ch)]].draw(TransformPen(pen, (k, 0, 0, -k, x, BASELINE)))
        letters.append(pen.getCommands())
    # The E drawn plain (2026-12-20): Unbounded's notched spine read as a flaw at small sizes. Same
    # bars and width, a straight spine as thick as the other stems.
    letters[3] = re.sub(r'([MV])(-?[\d.]+)(?: (-?[\d.]+))?', shift_e, PLAIN_E)
    out = {'w': LOCKUP['w'], 'h': LOCKUP['h'], 'mark': MARK, 'stroke': STROKE, 'size': SIZE, 'baseline': BASELINE,
           'letters': letters}
    with open(OUT, 'w') as fh:
        json.dump(out, fh, separators=(',', ':'))
        fh.write('\n')
    swift = ['import SwiftUI', 'import AppCore', '',
             '/* The launch curtain\'s name (window.__curtain in index.html): UPTEMPO, one path per letter (Unbounded',
             f'   800 outlines), in the lockup\'s {num(LOCKUP["w"])} x {num(LOCKUP["h"])} units (LaunchMotion.lockupW, lockupH); the mark is',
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

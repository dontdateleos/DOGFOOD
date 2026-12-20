"""UPTEMPO as outlines: writes tools/art/uptempo-word.json, the launch lockup in one set of units.

    pip install fonttools brotli
    python3 tools/uptempo-word.py

The lockup is the mark over the name, as the launch screen draws it (tools/build-launch.mjs). Every
copy of it draws from the JSON this writes: the launch images, the web app's launch curtain
(window.__curtain in index.html) and the Swift app's (native/App/CurtainArt.swift, which this
also writes). Outlines, not
the font, so neither app has to load Unbounded to show its own name.

Units: the lockup is 1033.2 wide and 509.8 tall. The mark's ink (the contour lines of
tools/art/uptempo-contours.json, 965.3 x 812.4 from (32.5, 62.8) in their 1024 box) fills the box `mark`,
centred over the name, as tall as the old three-leaf mark was (2026-12-20); the name is Unbounded 800 at 160 units (16 % of 1000), letter-spacing 0.01em, its
baseline at `baseline`. The letters' x are where Chromium set them (kerning included) when the
launch page was first drawn with the font, scaled to these units.
"""
import json, os
from fontTools.ttLib import TTFont
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
FONT = os.path.join(ROOT, 'tools/art/fonts/Unbounded-800.woff2')
OUT = os.path.join(ROOT, 'tools/art/uptempo-word.json')
SWIFT = os.path.join(ROOT, 'native/App/CurtainArt.swift')

WORD = 'UPTEMPO'
PLAIN_E = 'M417.4 369.8H530.4V399.6H454.4V416.7H525.6V442.9H454.4V460H531.1V489.8H417.4Z'
SIZE = 160.0
BASELINE = 489.8
X = [0.0, 143.02, 276.12, 410.35, 540.43, 742.8, 876.4]
LOCKUP = {'w': 1033.2, 'h': 509.8}
MARK = {'x': 344.4, 'y': 0.0, 'w': 344.4, 'h': 289.8}


class Rounded(SVGPathPen):
    def __init__(self, gs):
        super().__init__(gs, ntos=num)


def num(v):
    s = ('%.1f' % v).rstrip('0').rstrip('.')
    return '0' if s == '-0' else s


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
    letters[3] = PLAIN_E
    out = {'w': LOCKUP['w'], 'h': LOCKUP['h'], 'mark': MARK, 'size': SIZE, 'baseline': BASELINE, 'letters': letters}
    with open(OUT, 'w') as fh:
        json.dump(out, fh, separators=(',', ':'))
        fh.write('\n')
    swift = ['import SwiftUI', 'import AppCore', '',
             '/* The launch curtain\'s name (window.__curtain in index.html): UPTEMPO, one path per letter (Unbounded',
             '   800 outlines), in the lockup\'s 1033.2 x 509.8 units (LaunchMotion.lockupW, lockupH); the mark is',
             '   ContourMarkShape in LaunchMotion.markBox. Written by tools/uptempo-word.py from',
             '   tools/art/uptempo-word.json; do not edit by hand. */',
             'enum CurtainArt {',
             '    static let letters: [Path] = [']
    swift += [f'        "{d}"' + (',' if i < len(letters) - 1 else '') for i, d in enumerate(letters)]
    swift += ['    ].map(SVGPainter.pathData)', '}', '']
    with open(SWIFT, 'w') as fh:
        fh.write('\n'.join(swift))
    print(f'{OUT} and {SWIFT}: {len(letters)} letters, {sum(map(len, letters))} chars of path')


if __name__ == '__main__':
    main()

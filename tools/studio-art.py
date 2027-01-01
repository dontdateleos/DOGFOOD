"""The studio's art for the Swift app: writes native/App/StudioArt.swift.

    pip install fonttools brotli
    python3 tools/studio-art.py

The app carries the studio's crest at the foot of Settings (native/App/StudioCrest.swift); the short
Thinkswim opening it had is gone. It draws from here: the three heads (tools/art/thinkswim.json, the
studio site's own tracing) and the words as outlines of Space Grotesk (tools/art/fonts, OFL), so
the app does not load the font. Each line of words is one path at 100 units to the em, its
baseline at y = 0 and its middle at x = 0.
"""
import json, os
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
FONT = os.path.join(ROOT, 'tools/art/fonts/SpaceGrotesk-var.woff2')
ART = os.path.join(ROOT, 'tools/art/thinkswim.json')
SWIFT = os.path.join(ROOT, 'native/App/StudioArt.swift')

# name: (text, weight, letter-spacing in em), as the studio site sets them.
LINES = {
    'word': ('thinkswim', 700, -0.05),
    'est': ('EST. 2026 \u00b7 BRISBANE', 400, 0.34),
    'crestEst': ('EST.', 700, -2 / 46),
    'crestYear': ('2026', 700, -3 / 64),
}


def num(v):
    s = ('%.1f' % v).rstrip('0').rstrip('.')
    return '0' if s == '-0' else s


def outline(text, weight, spacing):
    font = instantiateVariableFont(TTFont(FONT), {'wght': weight})
    gs, cmap, upm = font.getGlyphSet(), font.getBestCmap(), font['head'].unitsPerEm
    k = 100.0 / upm
    adv = [gs[cmap[ord(c)]].width * k for c in text]
    total = sum(adv) + spacing * 100 * (len(text) - 1)
    x, parts = -total / 2, []
    for c, a in zip(text, adv):
        pen = SVGPathPen(gs, ntos=num)
        gs[cmap[ord(c)]].draw(TransformPen(pen, (k, 0, 0, -k, x, 0)))
        parts.append(pen.getCommands())
        x += a + spacing * 100
    return ''.join(parts), round(total, 1)


def main():
    art = json.load(open(ART))
    out = ['import SwiftUI', '',
           '/* The studio\'s art: the three heads of the Thinkswim crest (outlines in a 512 box, eye boxes) and',
           '   the words as outlines of Space Grotesk, 100 units to the em, baseline at y = 0, middle at x = 0.',
           '   Written by tools/studio-art.py from tools/art/thinkswim.json; do not edit by hand. */',
           'enum StudioArt {',
           '    struct Head: Sendable { let outline: Path; let eyes: [CGRect]; let colour: UInt32 }',
           '    static let oat: UInt32 = 0x%s, ink: UInt32 = 0x%s' % (art['oat'], art['ink']),
           '    static let heads: [Head] = [']
    for h in art['heads']:
        eyes = ', '.join('CGRect(x: %s, y: %s, width: %s, height: %s)' % tuple(num(v) for v in e) for e in h['eyes'])
        out.append('        Head(outline: SVGPainter.pathData("%s"), eyes: [%s], colour: 0x%s),' % (h['d'], eyes, h['colour']))
    out.append('    ]')
    out.append('    /// The crest\'s shield, in the crest\'s 400 x 520 box.')
    out.append('    static let shield: Path = SVGPainter.pathData("%s")' % art['shield'])
    for name, (text, weight, spacing) in LINES.items():
        d, w = outline(text, weight, spacing)
        out.append('    /// "%s", %s units wide.' % (text, num(w)))
        out.append('    static let %s: Path = SVGPainter.pathData("%s")' % (name, d))
    out.append('}')
    open(SWIFT, 'w').write('\n'.join(out) + '\n')
    print('wrote', os.path.relpath(SWIFT, ROOT))


if __name__ == '__main__':
    main()

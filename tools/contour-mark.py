"""The Uptempo mark, the owner's contour lines, for every app that draws it.

    python3 tools/contour-mark.py

The mark is drawn once, in tools/art/uptempo-contours.json: four centrelines in a 1024 box (inner
ring, middle ring, outer arc, top arc), stroked 34 wide with round caps and joins. This writes the
copies the apps draw from, so none of them is traced by hand:

  native/Shared/ContourMarkShape.swift   the Swift app's header, share card and launch curtain, and
                                         its widget (Shared is in both targets)
  ios/App/DogfoodWidget/DogfoodWidget.swift
                                         the current app's widget: its DogfoodMark, between the
                                         contour-mark markers (that target links nothing shared)
  index.html                             the web app's <symbol id="upt-mark">, between the
                                         contour-mark markers; the header logo, the launch
                                         curtain and the share card read their paths from it

tools/uptempo-mark.mjs reads the JSON itself (the launch images, the App Store pictures).
The icon (tools/art/uptempo-icon.svg) is the same lines with the open ends cut square at clipX;
everywhere else they keep their round ends.
"""
import json, os, re

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
SRC = os.path.join(ROOT, 'tools/art/uptempo-contours.json')
SWIFT = os.path.join(ROOT, 'native/Shared/ContourMarkShape.swift')
WIDGET = os.path.join(ROOT, 'ios/App/DogfoodWidget/DogfoodWidget.swift')
HTML = os.path.join(ROOT, 'index.html')
NAMES = ['inner', 'middle', 'outer', 'top']


def num(v):
    s = ('%.1f' % v).rstrip('0').rstrip('.')
    return '0' if s == '-0' else s


def load():
    d = json.load(open(SRC))
    lines = d['lines']
    assert [l['name'] for l in lines] == NAMES, [l['name'] for l in lines]
    out = []
    for l in lines:
        pts = [tuple(map(float, a.split())) for a in re.findall(r'[ML]\s*([-\d.]+\s+[-\d.]+)', l['d'])]
        assert l['d'].strip().endswith('Z') == l['closed'], l['name']
        out.append({'name': l['name'], 'closed': l['closed'], 'd': l['d'], 'pts': pts})
    sw = float(d['strokeWidth'])
    xs = [p[0] for l in out for p in l['pts']]
    ys = [p[1] for l in out for p in l['pts']]
    h = sw / 2
    ink = (min(xs) - h, min(ys) - h, max(xs) - min(xs) + sw, max(ys) - min(ys) + sw)
    return d, out, sw, tuple(round(v, 1) for v in ink)


def flat(l):
    return ' '.join(f'{num(x)} {num(y)}' for x, y in l['pts'])


def swift_shape(out, sw, ink):
    x, y, w, h = ink
    s = ['import SwiftUI', '',
         '/* THE UPTEMPO MARK: the owner\'s contour lines (2026-12-20), the app icon\'s drawing. Four',
         '   centrelines in a 1024 box, inner ring, middle ring, outer arc, top arc, stroked 34 wide with',
         '   round caps and joins. Written by tools/contour-mark.py from tools/art/uptempo-contours.json;',
         '   do not edit by hand. AppCoreTests checks it against the JSON and AppCore\'s UptempoMark.',
         '',
         '   As a Shape it is the lines\' outline, filled: fitted into the rect (aspect kept, centred), the',
         '   stroke scaled with it but never thinner than minimumLineWidth, so `.fill(colour)` works',
         '   wherever the old mark was filled. `lines` and `fit` give each line on its own (the launch',
         '   curtain trims them). The points are kept as text and read once: a literal array of 850',
         '   points is slow for the compiler. */',
         'struct ContourMarkShape: Shape {',
         f'    /// The lines\' width in the 1024 box.',
         f'    static let strokeWidth: CGFloat = {num(sw)}',
         '    /// The ink\'s bounds in the box: the centrelines\' bounds grown by half the stroke.',
         f'    static let inkBounds = CGRect(x: {num(x)}, y: {num(y)}, width: {num(w)}, height: {num(h)})',
         '    static let names = [' + ', '.join(f'"{l["name"]}"' for l in out) + ']',
         '    static let closed = [' + ', '.join('true' if l['closed'] else 'false' for l in out) + ']',
         '    /// Each line\'s centreline: x y pairs in the box, in drawing order.',
         '    static let points: [String] = [']
    s += [f'        "{flat(l)}"' + (',' if i < len(out) - 1 else '') for i, l in enumerate(out)]
    s += ['    ]',
          '    /// Each line as a path in the box (closed for the rings).',
          '    static let lines: [Path] = ContourMarkShape.points.indices.map { ContourMarkShape.line($0) }',
          '',
          '    static func line(_ i: Int) -> Path {',
          '        let v = points[i].split(separator: " ").compactMap { Double($0) }',
          '        var p = Path()',
          '        var k = 0',
          '        while k + 1 < v.count {',
          '            let pt = CGPoint(x: v[k], y: v[k + 1])',
          '            if k == 0 { p.move(to: pt) } else { p.addLine(to: pt) }',
          '            k += 2',
          '        }',
          '        if closed[i] { p.closeSubpath() }',
          '        return p',
          '    }',
          '',
          '    /// Box units to points when the ink is fitted into `r`.',
          '    static func scale(in r: CGRect) -> CGFloat {',
          '        min(r.width / inkBounds.width, r.height / inkBounds.height)',
          '    }',
          '',
          '    /// The box mapped into `r`: the ink fitted, aspect kept and centred.',
          '    static func fit(_ r: CGRect) -> CGAffineTransform {',
          '        let s = scale(in: r)',
          '        let ox = r.minX + (r.width - inkBounds.width * s) / 2',
          '        let oy = r.minY + (r.height - inkBounds.height * s) / 2',
          '        return CGAffineTransform(translationX: -inkBounds.minX, y: -inkBounds.minY)',
          '            .concatenating(CGAffineTransform(scaleX: s, y: s))',
          '            .concatenating(CGAffineTransform(translationX: ox, y: oy))',
          '    }',
          '',
          '    /// The stroke in points for the mark fitted into `r`: the drawing\'s own, but never under `minimum`.',
          '    static func lineWidth(in r: CGRect, minimum: CGFloat) -> CGFloat {',
          '        max(strokeWidth * scale(in: r), minimum)',
          '    }',
          '',
          '    /// All four centrelines, fitted into `r` (to stroke).',
          '    static func centrelines(in r: CGRect) -> Path {',
          '        var p = Path()',
          '        for l in lines { p.addPath(l) }',
          '        return p.applying(fit(r))',
          '    }',
          '',
          '    /// The thinnest the lines get, in points (a 24 pt mark would draw them 1 pt wide).',
          '    var minimumLineWidth: CGFloat = 1.4',
          '',
          '    func path(in r: CGRect) -> Path {',
          '        let w = Self.lineWidth(in: r, minimum: minimumLineWidth)',
          '        let style = StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round)',
          '        return Self.centrelines(in: r).strokedPath(style)',
          '    }',
          '}', '']
    return '\n'.join(s)


def widget_block(out, sw, ink):
    x, y, w, h = ink
    s = ['// contour-mark: written by tools/contour-mark.py from tools/art/uptempo-contours.json; do not edit by hand.',
         '/* The Uptempo mark: the owner\'s contour lines (the app icon), four centrelines in a 1024 box',
         '   stroked 34 wide, round caps and joins. Its outline, fitted into the rect and centred, the',
         '   lines never thinner than 1.4 pt; fill it. */',
         'struct DogfoodMark: Shape {',
         f'    static let ink = CGRect(x: {num(x)}, y: {num(y)}, width: {num(w)}, height: {num(h)})',
         '    static let closed = [' + ', '.join('true' if l['closed'] else 'false' for l in out) + ']',
         '    static let points: [String] = [']
    s += [f'        "{flat(l)}"' + (',' if i < len(out) - 1 else '') for i, l in enumerate(out)]
    s += ['    ]',
          '    static let lines: Path = {',
          '        var p = Path()',
          '        for (i, line) in DogfoodMark.points.enumerated() {',
          '            let v = line.split(separator: " ").compactMap { Double($0) }',
          '            var k = 0',
          '            while k + 1 < v.count {',
          '                let pt = CGPoint(x: v[k], y: v[k + 1])',
          '                if k == 0 { p.move(to: pt) } else { p.addLine(to: pt) }',
          '                k += 2',
          '            }',
          '            if DogfoodMark.closed[i] { p.closeSubpath() }',
          '        }',
          '        return p',
          '    }()',
          '    func path(in rect: CGRect) -> Path {',
          '        let b = Self.ink, s = min(rect.width / b.width, rect.height / b.height)',
          '        let ox = rect.minX + (rect.width - b.width * s) / 2, oy = rect.minY + (rect.height - b.height * s) / 2',
          '        let t = CGAffineTransform(translationX: -b.minX, y: -b.minY)',
          '            .concatenating(CGAffineTransform(scaleX: s, y: s))',
          '            .concatenating(CGAffineTransform(translationX: ox, y: oy))',
          f'        let style = StrokeStyle(lineWidth: max({num(sw)} * s, 1.4), lineCap: .round, lineJoin: .round)',
          '        return Self.lines.applying(t).strokedPath(style)',
          '    }',
          '}',
          '// end contour-mark']
    return '\n'.join(s)


def html_block(out, ink):
    x, y, w, h = ink
    paths = ''.join(f'<path class="upt-{l["name"]}" d="{l["d"]}"/>' for l in out)
    return ('<!-- contour-mark: the Uptempo mark (tools/art/uptempo-contours.json, written by tools/contour-mark.py; do not edit by hand).'
            ' The header logo, the launch curtain and the share card read these paths. -->'
            f'<svg id="upt-mark-defs" width="0" height="0" style="position:absolute;width:0;height:0" aria-hidden="true">'
            f'<symbol id="upt-mark" viewBox="{num(x)} {num(y)} {num(w)} {num(h)}">'
            f'<g fill="none" stroke-linecap="round" stroke-linejoin="round">{paths}</g></symbol></svg>'
            '<!-- end contour-mark -->')


def splice(path, start, end, block, fallback=None):
    text = open(path, encoding='utf8').read()
    i, j = text.find(start), text.find(end)
    if i < 0 or j < 0:
        if fallback is None:
            raise SystemExit(f'{path}: no {start!r} … {end!r} block')
        text = fallback(text, block)
    else:
        text = text[:i] + block + text[j + len(end):]
    open(path, 'w', encoding='utf8').write(text)


def main():
    d, out, sw, ink = load()
    with open(SWIFT, 'w') as fh:
        fh.write(swift_shape(out, sw, ink))
    splice(WIDGET, '// contour-mark:', '// end contour-mark', widget_block(out, sw, ink))
    splice(HTML, '<!-- contour-mark:', '<!-- end contour-mark -->', html_block(out, ink))
    print(f'{len(out)} lines, {sum(len(l["pts"]) for l in out)} points, ink {ink}: {SWIFT}, {WIDGET}, {HTML}')


if __name__ == '__main__':
    main()

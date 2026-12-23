/* THE UPTEMPO MARK, drawn once.
 *
 * The owner's contour lines (2026-12-20), the app icon's drawing: four centrelines in a 1024 box
 * (inner ring, middle ring, outer arc, top arc) stroked 34 wide with round caps and joins, kept in
 * tools/art/uptempo-contours.json. Cream on ink for the icon and the launch; the brand's volt stays
 * for the widget's mark and the launch wipe's edge. The launch images, the App Store pictures and
 * (through tools/contour-mark.py) the apps' own copies all draw these lines, so they cannot drift.
 *
 *   markSVG({ fill })            a standalone <svg> sized by its viewBox (the ink's bounds)
 *   markGroup(fill)              the four lines as a <g>, in the 1024 box
 */
import { readFileSync } from 'fs';
export const VOLT = '#D8FA36', INK = '#0A0A0A', CREAM = '#F3F0E8';
export const CONTOURS = JSON.parse(readFileSync(new URL('./art/uptempo-contours.json', import.meta.url), 'utf8'));
const SW = CONTOURS.strokeWidth;
/* The ink's bounds in the box: the centrelines' bounds grown by half the stroke. */
const pts = CONTOURS.lines.flatMap(l => [...l.d.matchAll(/[ML]\s*([-\d.]+)\s+([-\d.]+)/g)].map(m => [+m[1], +m[2]]));
const r1 = v => Math.round(v * 10) / 10;
const minX = Math.min(...pts.map(p => p[0])), maxX = Math.max(...pts.map(p => p[0]));
const minY = Math.min(...pts.map(p => p[1])), maxY = Math.max(...pts.map(p => p[1]));
export const MARK_VIEWBOX = { x: r1(minX - SW / 2), y: r1(minY - SW / 2), w: r1(maxX - minX + SW), h: r1(maxY - minY + SW) };
/** The four lines, stroked in `fill` (the colour of the mark), in box units. */
export const markGroup = (fill = CREAM, width = SW) =>
  `<g fill="none" stroke="${fill}" stroke-width="${width}" stroke-linecap="round" stroke-linejoin="round">${CONTOURS.lines.map(l => `<path d="${l.d}"/>`).join('')}</g>`;
export const markSVG = ({ fill = CREAM } = {}) => {
  const v = MARK_VIEWBOX;
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="${v.x} ${v.y} ${v.w} ${v.h}">${markGroup(fill)}</svg>`;
};

/* THE LOCKUP: the mark over UPTEMPO, as the launch screen draws it, in one set of units
   (tools/art/uptempo-word.json, written by tools/uptempo-word.py: 1033.2 x 783.7, the name as
   Archivo Bold Italic outlines, the mark's ink fitted into its box `mark`, centred over the name, stroked `stroke` wide).
   The launch images, the web curtain and the Swift curtain all draw this. */
export const LOCKUP = JSON.parse(readFileSync(new URL('./art/uptempo-word.json', import.meta.url), 'utf8'));
/** The lockup as SVG elements in LOCKUP units: the mark and the letters in cream, as the icon. */
export const lockupInner = ({ mark = CREAM, word = CREAM } = {}) => {
  const m = LOCKUP.mark, k = m.w / MARK_VIEWBOX.w;
  return `<g transform="translate(${m.x} ${m.y}) scale(${k.toFixed(6)}) translate(${-MARK_VIEWBOX.x} ${-MARK_VIEWBOX.y})">${markGroup(mark, LOCKUP.stroke)}</g>`
    + `<g fill="${word}">${LOCKUP.letters.map(d => `<path d="${d}"/>`).join('')}</g>`;
};

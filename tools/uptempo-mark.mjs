/* THE UPTEMPO MARK, drawn once.
 *
 * Three rounded parallelograms that rise and grow from left to right, traced over the
 * logo sheet (VOLT: #D8FA36 on #0A0A0A, cream #F3F0E8). Each one is a rounded rectangle
 * sheared so its sides lean and tilted so its base rises; the icons, the launch screens and
 * the header's small mark all draw from here, so they cannot drift apart.
 *
 *   markSVG({ fill })            a standalone <svg> sized by its viewBox
 *   markGroup(fill)              the three shapes as a <g>, in MARK_VIEWBOX units
 */
export const VOLT = '#D8FA36', INK = '#0A0A0A', CREAM = '#F3F0E8';
const leaf = (cx, cy, h) => {
  const w = h * 1.12, r = h * 0.26;
  return `<g transform="translate(${cx} ${cy}) rotate(-19) skewX(-34)"><rect x="${(-w / 2).toFixed(1)}" y="${(-h / 2).toFixed(1)}" width="${w.toFixed(1)}" height="${h}" rx="${r.toFixed(1)}"/></g>`;
};
export const MARK_VIEWBOX = { x: 22, y: 22, w: 706, h: 330 };
export const markGroup = (fill = VOLT) =>
  `<g fill="${fill}">${leaf(127, 262, 118)}${leaf(337, 210, 146)}${leaf(585, 150, 178)}</g>`;
export const markSVG = ({ fill = VOLT } = {}) => {
  const v = MARK_VIEWBOX;
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="${v.x} ${v.y} ${v.w} ${v.h}">${markGroup(fill)}</svg>`;
};

/* THE LOCKUP: the mark over UPTEMPO, as the launch screen draws it, in one set of units
   (tools/art/uptempo-word.json, written by tools/uptempo-word.py: 1033.2 x 509.8, the name as
   Unbounded 800 outlines). The launch images, the web curtain and the Swift curtain all draw this. */
import { readFileSync } from 'fs';
export const LOCKUP = JSON.parse(readFileSync(new URL('./art/uptempo-word.json', import.meta.url), 'utf8'));
/** The lockup as SVG elements in LOCKUP units: the mark in volt, the letters in cream. */
export const lockupInner = ({ mark = VOLT, word = CREAM } = {}) => {
  const m = LOCKUP.mark, k = m.w / MARK_VIEWBOX.w;
  return `<g transform="translate(${m.x} ${m.y}) scale(${k.toFixed(6)}) translate(${-MARK_VIEWBOX.x} ${-MARK_VIEWBOX.y})">${markGroup(mark)}</g>`
    + `<g fill="${word}">${LOCKUP.letters.map(d => `<path d="${d}"/>`).join('')}</g>`;
};

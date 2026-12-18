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

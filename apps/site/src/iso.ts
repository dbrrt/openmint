/** Isometric helpers: a point on the floor grid, `z` pixels up, as SVG x,y. */
export const at = (x: number, y: number, z = 0): [number, number] => [(x - y) * 0.866, (x + y) * 0.5 - z];

const path = (points: [number, number][]) =>
  `M${points.map(([x, y]) => `${x.toFixed(1)} ${y.toFixed(1)}`).join('L')}Z`;

/** The three visible faces of a box standing on the grid, `z` above it. */
export function box(x: number, y: number, w: number, d: number, h: number, z = 0) {
  const top = z + h;
  return {
    top: path([at(x, y, top), at(x + w, y, top), at(x + w, y + d, top), at(x, y + d, top)]),
    left: path([at(x, y + d, top), at(x + w, y + d, top), at(x + w, y + d, z), at(x, y + d, z)]),
    right: path([at(x + w, y, top), at(x + w, y + d, top), at(x + w, y + d, z), at(x + w, y, z)]),
  };
}

/** A transform that lays flat drawing on the plane `z` pixels up, with its origin at x,y. */
export function plane(x: number, y: number, z = 0) {
  const [px, py] = at(x, y, z);
  return `matrix(.866 .5 -.866 .5 ${px.toFixed(1)} ${py.toFixed(1)})`;
}

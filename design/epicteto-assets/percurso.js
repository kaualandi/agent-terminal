/**
 * @schema 2.28
 * @input periodo: number = 712
 * @input voce: color = #1D1D1F
 * @input mac: color = #F5F5F7
 */
const p = pencil.input.periodo, h = pencil.height, w = pencil.width;
const nodes = [];
const meias = Math.round(h / (p / 2));
for (let i = 0; i < meias; i++) {
  const ida = i % 2 === 0;
  const x0 = ida ? 0 : w, x1 = ida ? w : 0, y0 = i * p / 2, y1 = y0 + p / 2;
  const pt = (t) => {
    const a = 1 - t, c = p * 0.22;
    return [a*a*a*x0 + 3*a*a*t*x0 + 3*a*t*t*x1 + t*t*t*x1, a*a*a*y0 + 3*a*a*t*(y0+c) + 3*a*t*t*(y1-c) + t*t*t*y1];
  };
  const v0 = ida ? 0 : 0.5, m0 = ida ? 0.5 : 0;
  for (let k = 0; k <= 11; k++) {
    const q = pt(v0 + 0.5 * k / 11.6 + (ida ? 0 : 0.022));
    nodes.push({ type: "ellipse", name: "Passo", x: q[0] - 4, y: q[1] - 4, width: 8, height: 8, fill: pencil.input.voce });
  }
  let d = "";
  for (let k = 0; k <= 20; k++) { const q = pt(m0 + (ida ? 0.022 : 0) + (0.478) * k / 20); d += (k ? "L" : "M") + q[0].toFixed(1) + " " + q[1].toFixed(1); }
  nodes.push({ type: "path", name: "Trecho automático", x: 0, y: 0, width: w, height: h, viewBox: [0, 0, w, h], geometry: d, stroke: pencil.input.mac, strokeWidth: 5, strokeLinecap: "round", strokeLinejoin: "round" });
}
return nodes;

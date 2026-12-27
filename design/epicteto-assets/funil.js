/**
 * @schema 2.28
 * @input passos: number = 5
 * @input cor: color = #C96F00
 * @input traco: number = 3
 */
const n = Math.max(2, Math.floor(pencil.input.passos));
const w = pencil.width, h = pencil.height, cy = h / 2;
const slope = 0.688;
const nodes = [];
for (let i = 0; i < n; i++) {
  const t = i / (n - 1);
  const ponta = w * (0.24 + 0.76 * t);
  const dy = h / 2 * (0.42 + 0.58 * t);
  const dx = dy / slope;
  nodes.push({
    type: "path", name: "Passo " + (i + 1), x: 0, y: 0, width: w, height: h,
    viewBox: [0, 0, w, h],
    geometry: "M" + (ponta - dx) + " " + (cy - dy) + "L" + ponta + " " + cy + "L" + (ponta - dx) + " " + (cy + dy),
    stroke: pencil.input.cor, strokeWidth: pencil.input.traco,
    strokeLinecap: "round", strokeLinejoin: "round",
    opacity: 0.2 + 0.55 * t
  });
}
return nodes;

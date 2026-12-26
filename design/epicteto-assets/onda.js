/**
 * @schema 2.28
 * @input color: color = #000000
 * @input barra: number = 2
 * @input vao: number = 3
 * @input fase: number = 0
 */
const b = Math.max(1, pencil.input.barra), g = pencil.input.vao, H = pencil.height;
const n = Math.floor((pencil.width + g) / (b + g));
const out = [];
for (let i = 0; i < n; i++) {
  const fala = Math.abs(Math.sin((i + pencil.input.fase) * 0.23)) * (0.55 + 0.45 * Math.sin((i + pencil.input.fase) * 0.071 + 1));
  const h = Math.max(b, H * Math.min(1, 0.1 + fala * (0.45 + 0.55 * Math.random())));
  out.push({ type: "rectangle", name: "Barra " + (i + 1), x: i * (b + g), y: (H - h) / 2, width: b, height: h, cornerRadius: b / 2, fill: pencil.input.color });
}
return out;

/**
 * @schema 2.28
 * @input step: number = 8
 * @input color: color = #000000
 */
const s = Math.max(2, pencil.input.step);
const out = [];
for (let i = 0; i * s <= pencil.width; i++) {
  const major = i % 5 === 0;
  out.push({ type: "rectangle", name: "Traço " + i, x: i * s, y: 0, width: major ? 2 : 1, height: pencil.height, fill: pencil.input.color, opacity: major ? 0.9 : 0.4 });
}
return out;

/**
 * @schema 2.28
 * @input cor: color = #0A84FF
 * @input x: number = 300
 * @input fimX: number = 562
 * @input sessaoY: number = 152
 * @input topoY: number = 125
 * @input fimY: number = 792
 * @input ateBarra: boolean = true
 * @input dedoY: number = 0
 * @input dedoX: number = 292
 * @input raio: number = 34
 * @input pinoAcima: number = 262
 * @input pinoAbaixo: number = 574
 */
const i = pencil.input, X = i.x;
const f = v => v.toFixed(2);
let g = "M" + X + " " + i.topoY;
if (i.dedoY > 0) {
  const lado = (py, s) => {
    const dx = X - i.dedoX, dy = py - i.dedoY;
    const a = Math.atan2(dy, dx) + s * Math.acos(Math.min(1, i.raio / Math.hypot(dx, dy)));
    return f(i.dedoX + i.raio * Math.cos(a)) + " " + f(i.dedoY + i.raio * Math.sin(a));
  };
  g += " L" + X + " " + i.pinoAcima + " L" + lado(i.pinoAcima, 1) + " A" + i.raio + " " + i.raio + " 0 0 1 " + lado(i.pinoAbaixo, -1) + " L" + X + " " + i.pinoAbaixo;
}
g += i.ateBarra ? " L" + X + " " + (i.fimY - 12) + " Q" + X + " " + i.fimY + " " + (X + 12) + " " + i.fimY + " L" + i.fimX + " " + i.fimY : " L" + X + " " + i.fimY;
if (i.sessaoY > 0) g += " M" + (X - 64) + " " + i.sessaoY + " L" + (X - 12) + " " + i.sessaoY + " Q" + X + " " + i.sessaoY + " " + X + " " + (i.sessaoY + 12);
return [{ type: "path", name: "Fio", x: 0, y: 0, width: pencil.width, height: pencil.height, viewBox: [0, 0, pencil.width, pencil.height], geometry: g, stroke: i.cor, strokeWidth: 2, strokeLinecap: "round", strokeLinejoin: "round" }];

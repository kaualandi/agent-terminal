/** @resolution */
uniform vec2 u_resolution;
/** @sdf */
uniform sampler2D u_shape;
/**
 * @label Cor
 * @color
 * @default #f5f5f7
 */
uniform vec3 u_color;
/**
 * @label Bisel
 * @default 0.02
 * @range 0.002, 0.08
 */
uniform float u_bevel;
/**
 * @label Luz
 * @default 0.16
 * @range 0, 0.5
 */
uniform float u_light;
/**
 * @label Queda
 * @default 0.1
 * @range 0, 0.4
 */
uniform float u_fall;
void main() {
  vec2 uv = gl_FragCoord.xy / u_resolution;
  vec4 s = texture2D(u_shape, uv);
  float edge = 1.0 - smoothstep(0.0, u_bevel * u_resolution.x, s.r);
  vec2 g = length(s.gb) > 0.0001 ? normalize(s.gb) : vec2(0.0);
  float lit = dot(-g, normalize(vec2(-0.25, 1.0))) * edge * edge;
  vec3 c = u_color * (1.0 - u_fall * (1.0 - uv.y));
  c += lit * u_light;
  gl_FragColor = vec4(clamp(c, 0.0, 1.0), 1.0);
}
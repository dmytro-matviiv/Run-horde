shader_type spatial;
// Освітлення рахується у вершинах (як у haven_terrain): земля — гладка сітка
// 1–2 м, а попіксельний шейдер на телефоні лишається коротким.
render_mode cull_back, specular_disabled, vertex_lighting;

// ЗЕМЛЯ ВІДКРИТОГО СВІТУ. Усе обчислюється за СВІТОВИМИ координатами, тому
// шматки землі зшиваються без швів і ніщо не накладається зверху (жодних
// площин, що миготіли б на стику):
//   control_tex (світ 512×512 м): R — земля/стежка, G — скеля, B — бруківка,
//                                 A — сніг;  решта — трава;
//   колір вершини — множник кольору (ліс темніший, луки теплі, болото тьмяне);
//   крутий схил сам стає каменем (нахил береться з нормалі).
// Кожна текстура — безшовна, плюс шум «detail» ламає повтор плиток.

uniform sampler2D control_tex : filter_linear, repeat_disable;
uniform sampler2D detail_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D cobble_tex : source_color, filter_linear_mipmap, repeat_enable;

uniform float world_size = 512.0;
uniform float grass_scale = 0.16;
uniform float dirt_scale = 0.2;
uniform float rock_scale = 0.11;
uniform float cobble_scale = 0.3;
uniform vec3 snow_color : source_color = vec3(0.9, 0.93, 0.97);

varying vec3 world_pos;
varying float slope;

// Насиченість: 1 — як є, більше — яскравіше. На телефоні (Compatibility) налаштування
// Environment.adjustment не працюють, тому колір «пофарбовано» тут, у самій землі.
vec3 grade(vec3 c, float sat) {
	float l = dot(c, vec3(0.3, 0.59, 0.11));
	return max(mix(vec3(l), c, sat), vec3(0.0));
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	slope = 1.0 - clamp(wn.y, 0.0, 1.0);
}

void fragment() {
	vec2 p = world_pos.xz;
	vec2 cuv = (p + vec2(world_size * 0.5)) / world_size;
	vec4 c = texture(control_tex, cuv);
	float n1 = texture(detail_tex, p * 0.019).r;
	float n2 = texture(detail_tex, p * 0.083 + vec2(0.37, 0.71)).r;

	// Трава: два масштаби, один повернутий — повтор непомітний.
	vec3 grass = texture(grass_tex, p * grass_scale).rgb;
	vec3 grass2 = texture(grass_tex, vec2(p.y, -p.x) * grass_scale * 0.37 + vec2(0.31, 0.17)).rgb;
	grass = mix(grass, grass2, 0.3 + 0.35 * n1);
	grass = grade(grass, 1.12) * vec3(1.0, 0.99, 0.8);
	grass *= 0.84 + 0.32 * n2;

	vec3 dirt = texture(dirt_tex, p * dirt_scale).rgb;
	dirt = grade(dirt, 1.3) * vec3(1.06, 0.97, 0.82);
	dirt *= 0.88 + 0.24 * n1;

	// Камінь: на схилі — проєкція збоку, щоб не розтягувалась.
	float steep = smoothstep(0.28, 0.5, slope);
	vec2 rock_top = p * rock_scale;
	vec2 rock_side = vec2(p.x + p.y, world_pos.y * 1.3) * rock_scale;
	vec3 rock = texture(rock_tex, mix(rock_top, rock_side, steep)).rgb;
	rock = grade(rock, 1.6) * vec3(1.14, 1.0, 0.82);
	rock *= 0.85 + 0.3 * n2;

	vec3 cobble = grade(texture(cobble_tex, p * cobble_scale).rgb, 1.7) * vec3(1.18, 1.02, 0.78);

	float d = smoothstep(0.4, 0.6, c.r + (n2 - 0.5) * 0.35);
	float rock_w = max(c.g, smoothstep(0.16, 0.34, slope));
	float r = smoothstep(0.35, 0.65, rock_w + (n2 - 0.5) * 0.25);
	float k = smoothstep(0.4, 0.6, c.b + (n1 - 0.5) * 0.14);
	float sn = smoothstep(0.3, 0.7, c.a + (n1 - 0.5) * 0.3);

	vec3 col = mix(grass, dirt, d);
	col = mix(col, rock, r);
	col = mix(col, cobble, k);
	col = mix(col, snow_color * (0.92 + 0.08 * n2), sn);
	col *= COLOR.rgb * 2.0;
	ALBEDO = col;
	ROUGHNESS = 0.95;
}

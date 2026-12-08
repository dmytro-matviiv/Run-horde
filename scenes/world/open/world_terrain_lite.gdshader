shader_type spatial;
// ЗЕМЛЯ ДЛЯ СЛАБКИХ ТЕЛЕФОНІВ (якість «Низька»). Той самий малюнок, що й world_terrain,
// але на піксель лише ДВІ вибірки текстур замість восьми: карта «що де» і пакет яскравостей
// чотирьох текстур в одній картинці (make_ground_pack.py). Кольори — середні кольори тих
// текстур, шум для строкатості береться у вершинах.
render_mode cull_back, specular_disabled, vertex_lighting;

uniform sampler2D control_tex : filter_linear, repeat_disable;
uniform sampler2D detail_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D pack_tex : filter_linear_mipmap, repeat_enable;

uniform float world_size = 512.0;
uniform float pack_scale = 0.16;
// Кольори — як у телефона (sRGB); на ПК рушій сам перевів би їх у лінійні (source_color).
uniform vec3 grass_color : source_color = vec3(0.3314, 0.5558, 0.1318);
uniform vec3 grass_dry : source_color = vec3(0.437, 0.578, 0.142);
uniform vec3 dirt_color : source_color = vec3(0.551, 0.36, 0.1702);
uniform vec3 rock_color : source_color = vec3(0.5425, 0.4252, 0.3065);
uniform vec3 cobble_color : source_color = vec3(0.5786, 0.4531, 0.2789);
uniform vec3 snow_color : source_color = vec3(0.9, 0.93, 0.97);

varying vec2 ground;
varying vec3 grain;   // x — скеля від крутизни, y і z — шум

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	ground = world.xz;
	vec3 wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float n1 = textureLod(detail_tex, ground * 0.019, 3.0).r;
	float n2 = textureLod(detail_tex, ground * 0.083 + vec2(0.37, 0.71), 3.0).r;
	grain = vec3(smoothstep(0.16, 0.34, 1.0 - clamp(wn.y, 0.0, 1.0)), n1, n2);
}

void fragment() {
	vec4 c = texture(control_tex, ground / world_size + 0.5);
	vec4 t = texture(pack_tex, ground * pack_scale) * 2.0;
	float n1 = grain.y;
	float n2 = grain.z;

	float d = smoothstep(0.4, 0.6, c.r + (n2 - 0.5) * 0.35);
	float r = smoothstep(0.35, 0.65, max(c.g, grain.x) + (n2 - 0.5) * 0.25);
	float k = smoothstep(0.4, 0.6, c.b + (n1 - 0.5) * 0.14);
	float sn = smoothstep(0.3, 0.7, c.a + (n1 - 0.5) * 0.3);

	// яскравість камінців і травинок (з пакета) та великі плями (з шуму)
	vec4 m = t * vec4(0.78 + 0.44 * n2, 0.88 + 0.24 * n1, 0.85 + 0.3 * n2, 1.0);
	if (!OUTPUT_IS_SRGB) {
		m = pow(m, vec4(2.2));
	}
	// трава: з жовтуватими латками, як у повному шейдері
	vec3 col = mix(grass_color, grass_dry, smoothstep(0.45, 0.85, n1)) * m.r;
	col = mix(col, dirt_color * m.g, d);
	col = mix(col, rock_color * m.b, r);
	col = mix(col, cobble_color * m.a, k);
	col = mix(col, snow_color, sn);
	ALBEDO = col * COLOR.rgb * 2.0;
	ROUGHNESS = 0.95;
}

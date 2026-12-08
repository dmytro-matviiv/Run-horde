class_name SeeThrough
extends RefCounted

## ВІКНО ДО ГЕРОЯ. Усе, що опиняється між камерою й героєм (крони, каміння, арка, мури, дахи),
## розчиняється крапками в колі навколо нього; стовбури, трава й земля лишаються. Матеріали шматків
## світу (StandardMaterial3D) під час завантаження замінюються шейдером із тими самими текстурами й
## кольорами; положення героя шейдер бере з глобальних параметрів (project.godot → shader_globals).

## Радіус вікна на відстані героя, м.
const RADIUS := 3.0
## Усе, що ближче до камери (м), розчиняється зовсім, далі — поступово (камера за 11,5 м від героя).
const NEAR_FADE := Vector2(5.0, 8.5)
## Лишаються суцільними (за початком назви матеріалу).
const SOLID := ["Bark", "Grass", "Mushrooms"]

const CODE := """shader_type spatial;
render_mode vertex_lighting, %s;

global uniform vec4 see_through_hero;
global uniform vec4 see_through_up;

uniform vec4 albedo_color : source_color = vec4(1.0);
uniform sampler2D albedo_texture : source_color, hint_default_white, %s, repeat_enable;
uniform vec2 uv_scale = vec2(1.0);
uniform vec2 uv_offset = vec2(0.0);
uniform bool use_vertex_color = false;
uniform bool vertex_color_srgb = false;
uniform float roughness_value = 0.9;
uniform float specular_value = 0.3;
uniform vec3 emission_color : source_color = vec3(0.0);
uniform float emission_energy = 0.0;
uniform sampler2D glow_texture : source_color, hint_default_black, repeat_enable;
uniform vec2 near_fade = vec2(5.0, 8.5);
uniform float alpha_threshold = 0.5;

void vertex() {
	UV = UV * uv_scale + uv_offset;
	// Злиті поверхні міста (bake_lib) тримають колір у вершинах так, як його задано (sRGB).
	// Переводимо лише там, де рушій рахує в лінійному (ПК), — так само, як StandardMaterial3D:
	// на телефоні (Compatibility) шейдер і так працює в sRGB.
	if (vertex_color_srgb && !OUTPUT_IS_SRGB) {
		COLOR.rgb = mix(pow((COLOR.rgb + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), COLOR.rgb * (1.0 / 12.92),
				step(COLOR.rgb, vec3(0.04045)));
	}
}

void fragment() {
	float noise = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	// Лише в камері гри: у тінях проєкція ортогональна, і там нічого не вирізаємо.
	if (see_through_hero.w > 0.0 && PROJECTION_MATRIX[3][3] == 0.0) {
		// Впритул до камери (арка, крона над об'єктивом) — розчиняється.
		if (noise >= smoothstep(near_fade.x, near_fade.y, length(VERTEX))) {
			discard;
		}
		// Вікно до героя: лише те, що ближче за героя й вище за його пояс.
		vec3 hero = see_through_hero.xyz;
		if (VERTEX.z > hero.z + 0.7 && dot(VERTEX - hero, see_through_up.xyz) > -0.35) {
			vec2 offset = VERTEX.xy / -VERTEX.z - hero.xy / -hero.z;
			offset.y *= 0.8;
			float t = length(offset) * -hero.z / see_through_hero.w;
			if (t < 1.0 && noise >= mix(0.08, 1.0, smoothstep(0.6, 1.0, t))) {
				discard;
			}
		}
	}
	vec4 color = texture(albedo_texture, UV) * albedo_color;
	if (use_vertex_color) {
		color *= COLOR;
	}
	ALBEDO = color.rgb;
	ROUGHNESS = roughness_value;
	METALLIC = 0.0;
	SPECULAR = specular_value;
	EMISSION = emission_color * emission_energy;
%s}
"""

static var _materials := {}   # ознаки матеріалу -> ShaderMaterial
static var _shaders := {}     # варіант -> Shader

## Замінити матеріали щойно доданого шматка світу.
static func apply(chunk: Node) -> void:
	for node: Node in chunk.find_children("*", "GeometryInstance3D", true, false):
		if node is MeshInstance3D:
			var instance := node as MeshInstance3D
			if instance.mesh == null:
				continue
			for i in instance.mesh.get_surface_count():
				var override := instance.get_surface_override_material(i)
				if override != null:
					var replaced := convert_material(override)
					if replaced != null:
						instance.set_surface_override_material(i, replaced)
				else:
					_swap_surface(instance.mesh, i)
		elif node is MultiMeshInstance3D:
			var batch := (node as MultiMeshInstance3D).multimesh
			if batch != null and batch.mesh != null:
				for i in batch.mesh.get_surface_count():
					_swap_surface(batch.mesh, i)

static func _swap_surface(mesh: Mesh, surface: int) -> void:
	if not mesh is ArrayMesh:
		return
	var replaced := convert_material(mesh.surface_get_material(surface))
	if replaced != null:
		(mesh as ArrayMesh).surface_set_material(surface, replaced)

## Шейдерна копія матеріалу з вікном до героя, або null — лишити як є.
static func convert_material(source: Material) -> ShaderMaterial:
	var base := source as BaseMaterial3D
	if base == null:
		return null
	var title := base.resource_name if base.resource_name != "" else base.resource_path.get_file()
	for solid: String in SOLID:
		if title.begins_with(solid):
			return null
	var scissor := base.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	if base.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and not scissor:
		return null   # скло й інше напівпрозоре — як було
	var nearest := base.texture_filter == BaseMaterial3D.TEXTURE_FILTER_NEAREST \
		or base.texture_filter == BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	var texture := base.albedo_texture
	var glow := base.emission if base.emission_enabled else Color.BLACK
	var energy := base.emission_energy_multiplier if base.emission_enabled else 0.0
	var near_fade := NEAR_FADE
	if base.distance_fade_mode != BaseMaterial3D.DISTANCE_FADE_DISABLED:
		near_fade = Vector2(base.distance_fade_min_distance, base.distance_fade_max_distance)
	var key := var_to_str([texture.get_rid() if texture != null else RID(), base.albedo_color, base.cull_mode, scissor,
		nearest, base.alpha_scissor_threshold, base.uv1_scale, base.uv1_offset, base.vertex_color_use_as_albedo,
		base.vertex_color_is_srgb, base.roughness, base.metallic_specular, glow, energy, near_fade, base.emission_texture])
	if _materials.has(key):
		return _materials[key]
	var material := ShaderMaterial.new()
	material.resource_name = title
	material.shader = _shader(base.cull_mode, scissor, nearest, base.emission_enabled and base.emission_texture != null)
	material.set_shader_parameter(&"albedo_color", base.albedo_color)
	if texture != null:
		material.set_shader_parameter(&"albedo_texture", texture)
	material.set_shader_parameter(&"uv_scale", Vector2(base.uv1_scale.x, base.uv1_scale.y))
	material.set_shader_parameter(&"uv_offset", Vector2(base.uv1_offset.x, base.uv1_offset.y))
	material.set_shader_parameter(&"use_vertex_color", base.vertex_color_use_as_albedo)
	material.set_shader_parameter(&"vertex_color_srgb", base.vertex_color_use_as_albedo and base.vertex_color_is_srgb)
	material.set_shader_parameter(&"roughness_value", base.roughness)
	material.set_shader_parameter(&"specular_value", base.metallic_specular)
	material.set_shader_parameter(&"emission_color", Vector3(glow.r, glow.g, glow.b))
	material.set_shader_parameter(&"emission_energy", energy)
	if base.emission_enabled and base.emission_texture != null:
		material.set_shader_parameter(&"glow_texture", base.emission_texture)
	material.set_shader_parameter(&"near_fade", near_fade)
	material.set_shader_parameter(&"alpha_threshold", base.alpha_scissor_threshold)
	_materials[key] = material
	return material

## glowing: другу вибірку текстури (світіння) отримують лише матеріали, що справді світяться — решті не гальмує.
static func _shader(cull: BaseMaterial3D.CullMode, scissor: bool, nearest: bool, glowing: bool) -> Shader:
	var cull_mode := "cull_back"
	if cull == BaseMaterial3D.CULL_DISABLED:
		cull_mode = "cull_disabled"
	elif cull == BaseMaterial3D.CULL_FRONT:
		cull_mode = "cull_front"
	var key := "%s|%s|%s|%s" % [cull_mode, scissor, nearest, glowing]
	if not _shaders.has(key):
		var shader := Shader.new()
		var tail := "\tALPHA = color.a;\n\tALPHA_SCISSOR_THRESHOLD = alpha_threshold;\n" if scissor else ""
		if glowing:
			tail += "\tEMISSION += texture(glow_texture, UV).rgb * emission_energy;\n"
		shader.code = CODE % [cull_mode, "filter_nearest_mipmap" if nearest else "filter_linear_mipmap", tail]
		_shaders[key] = shader
	return _shaders[key]

## Щокадру: де на екрані герой (груди в координатах камери) і де «вгору».
static func update(camera: Camera3D, hero: Node3D) -> void:
	var to_view := camera.get_camera_transform().affine_inverse()
	var chest := to_view * (hero.global_position + Vector3.UP * 0.9)
	var up := to_view.basis * Vector3.UP
	RenderingServer.global_shader_parameter_set(&"see_through_hero", Vector4(chest.x, chest.y, chest.z, RADIUS))
	RenderingServer.global_shader_parameter_set(&"see_through_up", Vector4(up.x, up.y, up.z, 0.0))

## Вимкнути вікно (вихід зі світу).
static func disable() -> void:
	RenderingServer.global_shader_parameter_set(&"see_through_hero", Vector4.ZERO)

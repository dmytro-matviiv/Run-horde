extends RefCounted
class_name ArrowModels

## Моделі стріл (assets/models/arrows, будує dev_scripts/blender/make_arrows.py):
## спільні для луків героя й лучників-ворогів. Вістря дивиться в -Z.

const DIR := "res://assets/models/arrows/"

static var _meshes: Dictionary = {}

## Стріла потрібного вигляду; null — такої моделі немає.
static func instance(style: StringName) -> MeshInstance3D:
	var mesh := _mesh(style)
	if mesh == null:
		return null
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node

static func _mesh(style: StringName) -> Mesh:
	if _meshes.has(style):
		return _meshes[style]
	var mesh: Mesh = null
	var path := "%sarrow_%s.glb" % [DIR, style]
	if ResourceLoader.exists(path):
		var scene := (load(path) as PackedScene).instantiate()
		for child in scene.find_children("*", "MeshInstance3D", true, false):
			mesh = (child as MeshInstance3D).mesh
			break
		scene.free()
	_meshes[style] = mesh
	return mesh

extends Node3D

## Запікає пози статуй прологу в нерухомі сітки (GLB у RAW). Далі
## lite_statues.py у Blender спрощує їх і кладе в assets/models/story/statues/.
##   godot --headless res://dev_scripts/story/bake_statues.tscn

const RAW := "D:/RuneHorde_work/tmp/render/raw/"
## id: [стать, набір, кліп, мить]
const POSES := {
	"hit": ["male", "Sword4", "Hit_Chest", 0.25], "archer": ["female", "Archer3", "Pistol_Aim_Neutral", 0.3],
	"mage": ["male", "Mage3", "Spell_Simple_Shoot", 0.3], "shield": ["male", "Tank3", "Shield_OneShot", 0.45],
	"strike": ["female", "Sword3", "Sword_Attack", 0.5], "roll": ["male", "Archer2", "Roll", 0.3],
	"plea": ["female", "Mage2", "Idle_Talking", 1.0], "warden": ["male", "Tank5", "Sword_Idle", 0.2],
	"sage": ["female", "Mage5", "Idle_FoldArms", 0.4], "champion": ["male", "Sword5", "Sword_Idle", 0.6],
	"huntress": ["female", "Archer5", "Idle_FoldArms", 0.8],
}

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(RAW)
	for id: String in POSES:
		var pose: Array = POSES[id]
		var gear := {}
		for slot: Array in [["helmet", "Head"], ["chest", "Body"], ["legs", "Legs"], ["boots", "Feet"]]:
			gear[slot[0]] = {"parts": [String(pose[1]) + "_" + String(slot[1])], "tint": Color.WHITE, "rarity": "common"}
		var body := StoryActor.character({"gender": pose[0], "skin": 1, "hair": 1, "hair_color": 2, "beard": false, "eyes": 1}, gear)
		add_child(body)
		var players := body.find_children("*", "AnimationPlayer", true, false)
		if not players.is_empty():
			var anim := players[0] as AnimationPlayer
			anim.play(pose[2])
			anim.seek(float(pose[3]), true)
			anim.pause()
		await get_tree().process_frame
		var points := PackedVector3Array()
		var normals := PackedVector3Array()
		var indices := PackedInt32Array()
		for node: Node in body.find_children("*", "MeshInstance3D", true, false):
			var part := node as MeshInstance3D
			if part.mesh != null and part.is_visible_in_tree():
				_bake(part, self, points, normals, indices)
		body.free()
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_INDEX] = indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var holder := Node3D.new()
		var out := MeshInstance3D.new()
		out.mesh = mesh
		holder.add_child(out)
		add_child(holder)
		var document := GLTFDocument.new()
		var state := GLTFState.new()
		document.append_from_scene(holder, state)
		print("BAKE ", id, " ", document.write_to_filesystem(state, RAW + id + ".glb"), " tris=", indices.size() / 3)
		holder.free()
	get_tree().quit()

## Вершини частини в її позі (з кістками) — у простір parent.
func _bake(part: MeshInstance3D, parent: Node3D, points: PackedVector3Array, normals: PackedVector3Array,
		indices: PackedInt32Array) -> void:
	var bones: Array[Transform3D] = []
	var into := parent.global_transform.affine_inverse() * part.global_transform
	var skeleton := part.get_node_or_null(part.skeleton) as Skeleton3D
	if part.skin != null and skeleton != null:
		skeleton.force_update_all_bone_transforms()
		into = parent.global_transform.affine_inverse() * skeleton.global_transform
		for i in part.skin.get_bind_count():
			var bone := part.skin.get_bind_bone(i)
			if bone < 0:
				bone = skeleton.find_bone(part.skin.get_bind_name(i))
			bones.append(skeleton.get_bone_global_pose(maxi(bone, 0)) * part.skin.get_bind_pose(i))
	for surface in part.mesh.get_surface_count():
		var arrays: Array = part.mesh.surface_get_arrays(surface)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var faces: Variant = arrays[Mesh.ARRAY_INDEX]
		var face_normals: Variant = arrays[Mesh.ARRAY_NORMAL]
		if verts.is_empty() or faces == null or face_normals == null:
			continue
		var ids: Variant = arrays[Mesh.ARRAY_BONES]
		var weights: Variant = arrays[Mesh.ARRAY_WEIGHTS]
		var skinned := not bones.is_empty() and ids != null and weights != null
		var per: int = (ids as PackedInt32Array).size() / verts.size() if skinned else 0
		var start := points.size()
		points.resize(start + verts.size())
		normals.resize(start + verts.size())
		for v in verts.size():
			var at: Vector3 = verts[v]
			var up: Vector3 = face_normals[v]
			if skinned:
				var moved := Vector3.ZERO
				var turned := Vector3.ZERO
				for k in per:
					var weight: float = weights[v * per + k]
					if weight > 0.001:
						var bone_at: Transform3D = bones[ids[v * per + k]]
						moved += bone_at * at * weight
						turned += bone_at.basis * up * weight
				at = moved
				up = turned
			points[start + v] = into * at
			normals[start + v] = (into.basis * up).normalized()
		var from := indices.size()
		var list: PackedInt32Array = faces
		indices.resize(from + list.size())
		for i in list.size():
			indices[from + i] = start + list[i]

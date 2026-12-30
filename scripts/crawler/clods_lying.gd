class_name ClodsLying
extends Node3D
## The clods that the tracks have turned out, thousands of them, the oldest go first. Where they
## lie is known here, how high is worked out by the shader from the same pictures as the ground.

const BATCH := 512
const BATCHES := 18

var _all: Array[MultiMeshInstance3D] = []
var _next := 0
var _boxes: Array[AABB] = []


func _init(skin: ShaderMaterial) -> void:
	var mesh := Clods.lump()
	mesh.surface_set_material(0, skin)
	for i in BATCHES:
		var m := MultiMesh.new()
		m.transform_format = MultiMesh.TRANSFORM_3D
		m.mesh = mesh
		m.instance_count = BATCH
		m.visible_instance_count = 0
		var node := MultiMeshInstance3D.new()
		node.multimesh = m
		node.visibility_range_end = 60.0
		add_child(node)
		_all.append(node)
		_boxes.append(AABB())


func take(work: Mudwork, map: BogMap) -> void:
	for c in work.clods:
		var b := _next / BATCH
		var i := _next % BATCH
		var m := _all[b].multimesh
		if i == 0:
			m.visible_instance_count = 0
		var at := Vector3(c.x, map.virgin(c.x, c.y), c.y)
		var turned := Basis.from_euler(Vector3(randf_range(-0.7, 0.7), randf() * TAU, randf_range(-0.7, 0.7)))
		m.set_instance_transform(i, Transform3D(turned.scaled_local(Vector3(c.z * randf_range(0.8, 1.5), c.z, c.z)), at))
		m.visible_instance_count = i + 1
		var box := AABB(at - Vector3.ONE, Vector3.ONE * 2.0)
		_boxes[b] = box if i == 0 else _boxes[b].merge(box)
		_all[b].custom_aabb = _boxes[b]
		_next = (_next + 1) % (BATCH * BATCHES)
	work.clods.clear()


func forget() -> void:
	_next = 0
	for node in _all:
		node.multimesh.visible_instance_count = 0

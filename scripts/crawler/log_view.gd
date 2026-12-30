class_name LogView
extends Node3D
## Draws the felled trunks where LogPile has them.

var pile: LogPile
var _nodes: Array[MeshInstance3D] = []


func _init(logs: LogPile, grain: Texture2D) -> void:
	pile = logs
	var skins := []
	for i in 2:
		var m := ShaderMaterial.new()
		m.shader = load("res://scripts/crawler/trunk.gdshader")
		m.set_shader_parameter("grain", grain)
		m.set_shader_parameter("birch", float(i))
		skins.append(m)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	for t in pile.all:
		var p := Parts.new()
		var h := t.long * 0.5
		var prof := [Vector2(-h, 0.0), Vector2(-h, t.r * 0.94)]
		for k in 7:
			prof.append(Vector2(lerpf(-h, h, (k + 0.3) / 7.6), t.r * rng.randf_range(0.94, 1.05)))
		prof.append_array([Vector2(h, t.r * 0.92), Vector2(h, 0.0)])
		p.use(Color.WHITE, 0.9)
		p.lathe(prof, Transform3D.IDENTITY, 11)
		for k in 3 if not t.fixed else 0:          # stubs of branches
			var a := rng.randf() * TAU
			var y := rng.randf_range(-0.8, 0.8) * h
			var out := Vector3(cos(a), rng.randf_range(0.1, 0.6), sin(a)).normalized()
			p.rod(Vector3(0, y, 0), Vector3(0, y, 0) + out * (t.r + rng.randf_range(0.05, 0.22)), t.r * 0.16, 6)
		var node := p.node(self, skins[int(t.birch)])
		_nodes.append(node)
	live(true)


func live(all := false) -> void:
	for i in _nodes.size():
		var t := pile.all[i]
		if not all and t.awake <= 0.0:
			continue
		var y := t.axis()
		var x := y.cross(Vector3.UP if absf(y.y) < 0.9 else Vector3.RIGHT).normalized()
		_nodes[i].transform = Transform3D(Basis(x, y, x.cross(y)) * Basis(Vector3.UP, t.turned), (t.a + t.b) * 0.5)

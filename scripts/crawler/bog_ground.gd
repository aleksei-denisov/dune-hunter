class_name BogGround
extends Node3D
## Draws BogMap. Nine square grids around the camera, each twice as coarse as the one inside
## it, take their heights from pictures of the map on the graphics card, so a rut appears the
## moment a track has pressed it. The ruts come from Mudwork in two pictures: a fine one of
## 102 m around the camera and a coarse one of the whole map.

const QUADS := 128
const FINE := 0.05            # m between points of the finest grid
const LEVELS := 9
const WINDOW := 1024          # points of the fine picture, one every Mudwork.CELL

var map: BogMap
var skin := ShaderMaterial.new()
var water := ShaderMaterial.new()
var clay := ShaderMaterial.new()      # clods
var clods: ClodsLying
var grain: NoiseTexture2D
var _rings: Array[MeshInstance3D] = []
var _fine_img: Image
var _fine: ImageTexture
var _far_img: Image
var _far: ImageTexture
var _shown := {}              # Vector2i square -> Vector2i place in the fine picture
var _middle := Vector2i(1 << 20, 0)
var _wait := 0.0
var _empty: Image


func _init(on: BogMap) -> void:
	map = on
	skin.shader = load("res://scripts/crawler/bog.gdshader")
	water.shader = load("res://scripts/crawler/bog_water.gdshader")
	grain = NoiseTexture2D.new()
	grain.width = 512
	grain.height = 512
	grain.seamless = true
	grain.generate_mipmaps = true
	grain.noise = WorldField.stain_noise()
	clay.shader = load("res://scripts/crawler/clod.gdshader")
	for m in [skin, water, clay]:
		m.set_shader_parameter("grain", grain)
	for t in ["t_soil:soil", "c_soil:soil_color", "t_mud:mud", "t_rock:rock"]:
		skin.set_shader_parameter(t.get_slice(":", 0), load("res://assets/textures/%s.png" % t.get_slice(":", 1)))
	_upload()
	var whole := _grid(0)
	var ring := _grid(QUADS / 4 - 2)        # the grid inside it covers the middle
	for l in LEVELS:
		var node := MeshInstance3D.new()
		node.mesh = whole if l == 0 else ring
		node.material_override = skin
		node.set_instance_shader_parameter("gap", FINE * (1 << l))
		node.custom_aabb = AABB(Vector3(-2000, -20, -2000), Vector3(4000, 160, 4000))
		if l > 2:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_rings.append(node)
	var sheet := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(800, 330)
	plane.subdivide_width = 199
	plane.subdivide_depth = 79
	sheet.mesh = plane
	sheet.material_override = water
	sheet.position = Vector3(370, 0, 480)
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sheet)
	clods = ClodsLying.new(clay)
	add_child(clods)


static func _picture(a: PackedFloat32Array, format: Image.Format, mips: bool) -> ImageTexture:
	var img := Image.create_from_data(BogMap.N, BogMap.N, false, Image.FORMAT_RF, a.to_byte_array())
	if format != Image.FORMAT_RF:
		img.convert(format)
	if mips:
		img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _upload() -> void:
	var top := PackedFloat32Array()
	top.resize(map.bed.size())
	for i in top.size():
		top[i] = map.bed[i] + map.mud[i]
	var high := _picture(top, Image.FORMAT_RF, false)
	for m in [skin, water, clay]:
		m.set_shader_parameter("t_high", high)
	skin.set_shader_parameter("t_slope_x", _picture(map.slope_x, Image.FORMAT_RH, true))
	skin.set_shader_parameter("t_slope_z", _picture(map.slope_z, Image.FORMAT_RH, true))
	skin.set_shader_parameter("t_deep", _picture(map.mud, Image.FORMAT_RH, true))
	skin.set_shader_parameter("t_pool", _picture(map.pool, Image.FORMAT_RH, false))
	skin.set_shader_parameter("t_wet", _picture(map.soup, Image.FORMAT_R8, true))
	skin.set_shader_parameter("t_stone", _picture(map.stony, Image.FORMAT_R8, true))
	skin.set_shader_parameter("t_road", _picture(map.worn, Image.FORMAT_R8, true))
	_fine_img = Image.create(WINDOW, WINDOW, false, Image.FORMAT_RGH)
	_fine = ImageTexture.create_from_image(_fine_img)
	var side := int(BogMap.SIZE / Mudwork.SPAN) * Mudwork.FAR
	_far_img = Image.create(side, side, false, Image.FORMAT_RGH)
	_far = ImageTexture.create_from_image(_far_img)
	_empty = Image.create(Mudwork.SIDE, Mudwork.SIDE, false, Image.FORMAT_RGH)
	for m in [skin, clay]:
		m.set_shader_parameter("t_rut", _fine)
		m.set_shader_parameter("t_far", _far)


## A flat square of QUADS x QUADS, corners at whole numbers, `free` squares left out each way
## from the middle.
static func _grid(free: int) -> ArrayMesh:
	var side := QUADS + 1
	var v := PackedVector3Array()
	v.resize(side * side)
	var ix := PackedInt32Array()
	for j in side:
		for i in side:
			v[j * side + i] = Vector3(i - QUADS / 2, 0, j - QUADS / 2)
	for j in QUADS:
		for i in QUADS:
			if maxi(absi(2 * i + 1 - QUADS), absi(2 * j + 1 - QUADS)) < 2 * free:
				continue
			var a := j * side + i
			ix.append_array([a, a + 1, a + side, a + 1, a + side + 1, a + side])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


## Every frame. eye = the camera, near = what it looks at from close by.
func update(dt: float, near: Vector3) -> void:
	for l in LEVELS:
		var gap := FINE * (1 << l)
		var c := Vector2(snappedf(near.x, gap * 2.0), snappedf(near.z, gap * 2.0))
		_rings[l].set_instance_shader_parameter("middle", c)
		var inner := FINE * (1 << (l - 1))
		var hole := Vector3(snappedf(near.x, inner * 2.0), snappedf(near.z, inner * 2.0), inner * QUADS * 0.5) if l > 0 else Vector3(0, 0, -1)
		_rings[l].set_instance_shader_parameter("hole", hole)
	_wait -= dt
	if _wait <= 0.0:
		_wait = 0.033
		_draw_ruts(near)
	for m in [skin, clay]:
		m.set_shader_parameter("near", Vector2(near.x, near.z))
	clods.take(map.work, map)


func _draw_ruts(near: Vector3) -> void:
	var here := Vector2i(floori(near.x / Mudwork.SPAN), floori(near.z / Mudwork.SPAN))
	var half := Mudwork.AROUND / 2
	var changed := false
	if here != _middle:
		_middle = here
		# the picture wraps around: every square has its own place in it
		for j in range(here.y - half, here.y + half):
			for i in range(here.x - half, here.x + half):
				var place := Vector2i(posmod(i, Mudwork.AROUND), posmod(j, Mudwork.AROUND))
				var k := Vector2i(i, j)
				if _shown.get(place) == k:
					continue
				_shown[place] = k
				changed = true
				var s: Mudwork.Square = map.work.squares.get(k)
				if s:
					s.fresh = true
				else:
					_fine_img.blit_rect(_empty, Rect2i(0, 0, Mudwork.SIDE, Mudwork.SIDE), place * Mudwork.SIDE)
	var far := false
	for k: Vector2i in map.work.squares:
		var s: Mudwork.Square = map.work.squares[k]
		if not s.fresh:
			continue
		s.fresh = false
		var img := Image.create_from_data(Mudwork.SIDE, Mudwork.SIDE, false, Image.FORMAT_RGF, s.a.to_byte_array())
		img.convert(Image.FORMAT_RGH)
		var place := Vector2i(posmod(k.x, Mudwork.AROUND), posmod(k.y, Mudwork.AROUND))
		if _shown.get(place) == k:
			_fine_img.blit_rect(img, Rect2i(0, 0, Mudwork.SIDE, Mudwork.SIDE), place * Mudwork.SIDE)
			changed = true
		img.resize(Mudwork.FAR, Mudwork.FAR, Image.INTERPOLATE_TRILINEAR)
		_far_img.blit_rect(img, Rect2i(0, 0, Mudwork.FAR, Mudwork.FAR), k * Mudwork.FAR)
		far = true
	if changed:
		_fine.update(_fine_img)
	if far:
		_far.update(_far_img)


## All ruts are gone.
func forget() -> void:
	clods.forget()
	_shown.clear()
	_middle = Vector2i(1 << 20, 0)
	_fine_img.fill(Color.BLACK)
	_far_img.fill(Color.BLACK)
	_fine.update(_fine_img)
	_far.update(_far_img)

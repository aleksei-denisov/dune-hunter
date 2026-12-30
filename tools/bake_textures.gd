extends SceneTree
## Draws the ground textures in assets/textures from noise. Only needed after a change of bake.gdshader:
##   godot --path . --script res://tools/bake_textures.gd

const SIZE := 1024
const NAMES := ["sand", "soil", "soil_color", "rock", "mud"]


func _init() -> void:
	_run.call_deferred()


func _noise(cellular: bool, octaves: int, noise_seed: int) -> ImageTexture:
	var n := FastNoiseLite.new()
	n.seed = noise_seed
	n.noise_type = FastNoiseLite.TYPE_CELLULAR if cellular else FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	if cellular:
		n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	n.fractal_octaves = octaves
	n.frequency = 6.0 / SIZE
	return ImageTexture.create_from_image(n.get_seamless_image(SIZE, SIZE))


func _run() -> void:
	var soft := _noise(false, 7, 3)
	var cells := _noise(true, 4, 9)
	for i in NAMES.size():
		var v := SubViewport.new()
		v.size = Vector2i(SIZE, SIZE)
		v.disable_3d = true
		v.render_target_update_mode = SubViewport.UPDATE_ONCE
		root.add_child(v)
		var m := ShaderMaterial.new()
		m.shader = load("res://tools/bake.gdshader")
		m.set_shader_parameter("fb", soft)
		m.set_shader_parameter("ce", cells)
		m.set_shader_parameter("what", i)
		m.set_shader_parameter("wind", Vector2(DuneField.WIND.x, DuneField.WIND.y).normalized())
		var c := ColorRect.new()
		c.size = Vector2(SIZE, SIZE)
		c.material = m
		v.add_child(c)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var img := v.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		img.save_png("res://assets/textures/%s.png" % NAMES[i])
	quit()

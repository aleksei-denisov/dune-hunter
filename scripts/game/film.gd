class_name Film
extends CompositorEffect
## What a camera does to the picture: it needs a moment to get used to light and shade, what
## rushes past is smeared, and the sun leaves its marks in the lens. Works on the 3D picture
## before it is scaled up, so the figures on the screen stay sharp.

const SHUTTER := 1.0 / 150.0      # s that the picture is exposed

var smear := 1.0                  # 0 .. 1
var flare := 1.0                  # 0 .. 1
var eye := 0.75                   # steps of brightness the eye may open or close, 0 = not at all
var to_sun := Vector3.UP
var tint := Color.WHITE
var shift := Vector3.ZERO         # the world has been moved by this much since the last frame
var forget := false               # a new place: the eye is used to it at once

var _rd: RenderingDevice
var _shader: RID
var _pipe: RID
var _state: RID
var _sampler: RID
var _was := Transform3D.IDENTITY
var _last := 0
var _seen := false


func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	needs_motion_vectors = true
	access_resolved_color = true
	access_resolved_depth = true
	RenderingServer.call_on_render_thread(_build)


func _build() -> void:
	_rd = RenderingServer.get_rendering_device()
	if _rd == null:
		return
	_shader = _rd.shader_create_from_spirv(load("res://scripts/game/film.glsl").get_spirv())
	_pipe = _rd.compute_pipeline_create(_shader)
	_state = _rd.storage_buffer_create(32, PackedFloat32Array([0, 0, 1, 0, 0, 0, 0, 0]).to_byte_array())
	var s := RDSamplerState.new()
	s.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	s.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	_sampler = _rd.sampler_create(s)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _rd:
		for r in [_state, _sampler, _shader]:      # the pipeline goes with its shader
			if r.is_valid():
				_rd.free_rid(r)


func _render_callback(_kind: int, data: RenderData) -> void:
	if _rd == null or not _pipe.is_valid():
		return
	var bufs := data.get_render_scene_buffers() as RenderSceneBuffersRD
	var scene := data.get_render_scene_data() as RenderSceneDataRD
	if bufs == null or scene == null:
		return
	var size := bufs.get_internal_size()
	if size.x == 0 or size.y == 0:
		return
	var tick := Time.get_ticks_usec()
	var dt := clampf((tick - _last) * 1e-6, 0.001, 0.1)
	_last = tick
	var cam := scene.get_cam_transform()
	var lens := scene.get_cam_projection()
	# as the chip gets it: upside down, near = 1, and shaken a little from frame to frame
	lens.y = -lens.y
	lens.z.x = 0.0
	lens.z.y = 0.0
	var was := Transform3D(_was.basis, _was.origin - shift)
	shift = Vector3.ZERO
	# a cut to another place is not a movement
	var cut := not _seen or was.origin.distance_to(cam.origin) > 6.0 or was.basis.z.dot(cam.basis.z) < 0.7
	_was = cam
	_seen = true
	if forget:
		forget = false
		_rd.buffer_update(_state, 0, 32, PackedFloat32Array([0, 0, 1, 0, 0, 0, 0, 0]).to_byte_array())
	var before := lens * Projection(was.affine_inverse() * cam)
	var half := Vector2(1.0 / lens.x.x, 1.0 / lens.y.y)
	var s := cam.basis.inverse() * to_sun
	var at := Vector2(-9, -9)
	var strength := 0.0
	if s.z < -0.05 and flare > 0.0:
		at = Vector2(0.5 - 0.5 * s.x / s.z / half.x, 0.5 + 0.5 * s.y / s.z / half.y)
		var out := maxf(absf(at.x - 0.5), absf(at.y - 0.5))
		strength = flare * (1.0 - smoothstep(0.46, 0.51, out))
	var push := PackedFloat32Array()
	for v in [before.x, before.y, before.z, before.w]:
		push.append_array([v.x, v.y, v.z, v.w])
	push.append_array([half.x, half.y, lens.w.z, lens.z.z])
	push.append_array([0.0 if cut else smear * minf(SHUTTER / dt, 1.0), size.x * 0.035, dt, 0.0])
	push.append_array([at.x, at.y, strength, 0.0])
	push.append_array([tint.r, tint.g, tint.b, eye])
	var color := bufs.get_color_layer(0)
	if not bufs.has_texture("film", "copy"):
		var use := RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT
		bufs.create_texture("film", "copy", RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT, use, RenderingDevice.TEXTURE_SAMPLES_1, size, 1, 1, true, false)
	var copy := bufs.get_texture("film", "copy")
	var there := _set_of(bufs, color, copy)
	var back := _set_of(bufs, copy, color)
	for job in 3:
		push[23] = job
		var bytes := push.to_byte_array()
		var list := _rd.compute_list_begin()
		_rd.compute_list_bind_compute_pipeline(list, _pipe)
		_rd.compute_list_bind_uniform_set(list, back if job == 2 else there, 0)
		_rd.compute_list_set_push_constant(list, bytes, bytes.size())
		if job == 0:
			_rd.compute_list_dispatch(list, 1, 1, 1)
		else:
			_rd.compute_list_dispatch(list, ceili(size.x / 8.0), ceili(size.y / 8.0), 1)
		_rd.compute_list_end()


func _set_of(bufs: RenderSceneBuffersRD, from: RID, to: RID) -> RID:
	return UniformSetCacheRD.get_cache(_shader, 0, [_with(0, from), _with(1, bufs.get_depth_layer(0)), _with(2, bufs.get_velocity_layer(0)),
			_bare(3, RenderingDevice.UNIFORM_TYPE_IMAGE, to), _bare(4, RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, _state)])


func _with(slot: int, tex: RID) -> RDUniform:
	var u := _bare(slot, RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, _sampler)
	u.add_id(tex)
	return u


func _bare(slot: int, kind: int, id: RID) -> RDUniform:
	var u := RDUniform.new()
	u.binding = slot
	u.uniform_type = kind
	u.add_id(id)
	return u

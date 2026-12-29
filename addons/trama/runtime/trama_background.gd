@tool
class_name TramaBackground
extends Control
## Procedural mood background. apply() glides numeric parameters; when the
## style or overlay changes it cross-fades a second layer on top.
##
## set_quality(scale, fps): below full quality the shader draws into a
## smaller off-screen viewport, refreshed at most `fps` times a second, and
## is scaled up. Measured with software rendering at 1280×720: 75% at 30 fps
## takes about 60% of the full cost, 50% about 28% (thin rain gets dotted).
##
## The raymarched 3D styles (STYLE_3D_SCALE) are instead drawn into an
## off-screen viewport at a *higher* resolution and downsampled, so their hard
## edges are antialiased (supersampling). The cheap 2D styles draw straight at
## the chosen resolution.

const SHADER := preload("res://addons/trama/runtime/mood_background.gdshader")
const FADE := 1.8
## Styles from this index up in TramaMoods.BG_STYLES are the raymarched 3D
## scenes (peaks, monoliths, …). They are rendered at STYLE_3D_SCALE times the
## chosen resolution and downsampled with a linear filter, which antialiases
## and sharpens their silhouettes, grid lines and fine detail.
const FIRST_3D_STYLE := 15
const STYLE_3D_SCALE := 1.5
## The "woods" style is drawn with real 3D meshes (see trama_woods3d.gd) on a
## layer of its own, not the fragment shader, so it is handled separately.
const WOODS_STYLE := "woods"
const WOODS := preload("res://addons/trama/runtime/trama_woods3d.gd")

var _a: ColorRect
var _b: ColorRect
var _cur: Dictionary = {}
var _tween: Tween
var _fading_to: Dictionary = {}
## Redraw every frame even where the screen only refreshes on change
## (the editor), so animated overlays keep moving.
var force_redraw := false
## Resolution of the shader (1 = full) and its refresh rate (0 = every frame).
var render_scale := 1.0
var max_fps := 0.0
## Extra resolution factor applied on top of render_scale for the 3D styles
## (1.0 = the cheap 2D styles draw at full resolution).
var _style_scale := 1.0
## Set when a quality/style change was requested before we were in the tree.
var _quality_dirty := false
## The real-3D forest layer (lazily created), shown on top for woods moods.
var _woods: WOODS
var _woods_tween: Tween

var _vp: SubViewport
var _view: TextureRect
var _since_draw := 0.0
## The picture over the shader (bg.image): two layers for cross-fades.
var _img: TextureRect
var _img_old: TextureRect
var _img_path := ""
var _img_tween: Tween


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true
	_a = _layer()
	_b = _layer()
	_b.visible = false


func _image_layer() -> TextureRect:
	var t := TextureRect.new()
	t.set_anchors_preset(PRESET_FULL_RECT)
	t.mouse_filter = MOUSE_FILTER_IGNORE
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	t.modulate.a = 0.0
	add_child(t)
	return t


## Shows the bg.image picture (cross-fading from the previous one).
func _apply_image(bg: Dictionary, secs: float) -> void:
	var path := str(bg.get("image", ""))
	var fit := str(bg.get("image_fit", "cover"))
	var opacity := float(bg.get("image_opacity", 1.0))
	if _img == null and path == "":
		return
	if _img == null:
		_img_old = _image_layer()
		_img = _image_layer()
	var mode := TextureRect.STRETCH_KEEP_ASPECT_COVERED
	match fit:
		"contain": mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		"stretch": mode = TextureRect.STRETCH_SCALE
	_img.stretch_mode = mode
	# keep the layers above the shader (and the reduced-quality view)
	move_child(_img_old, -1)
	move_child(_img, -1)
	if _img_tween and _img_tween.is_running():
		_img_tween.kill()
	if path == _img_path:
		if secs <= 0.0 or not is_inside_tree():
			_img.modulate.a = opacity if path != "" else 0.0
		else:
			_img_tween = create_tween()
			_img_tween.tween_property(_img, "modulate:a", opacity if path != "" else 0.0, secs)
		return
	# a new picture: the current one becomes the old layer and fades out
	_img_old.texture = _img.texture
	_img_old.stretch_mode = _img.stretch_mode
	_img_old.modulate.a = _img.modulate.a
	_img.texture = TramaMoods.load_image(path) if path != "" else null
	_img_path = path
	_img.modulate.a = 0.0
	var target := opacity if _img.texture else 0.0
	if secs <= 0.0 or not is_inside_tree():
		_img.modulate.a = target
		_img_old.modulate.a = 0.0
		return
	_img_tween = create_tween().set_parallel()
	_img_tween.tween_property(_img, "modulate:a", target, secs)
	_img_tween.tween_property(_img_old, "modulate:a", 0.0, secs)


func _ready() -> void:
	if _cur.is_empty():
		apply(TramaMoods.get_preset("calm")["bg"], true)


func _layer() -> ColorRect:
	var r := ColorRect.new()
	r.set_anchors_preset(PRESET_FULL_RECT)
	r.mouse_filter = MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = SHADER
	r.material = m
	add_child(r)
	return r


func _process(delta: float) -> void:
	if _vp:
		_since_draw += delta
		if max_fps <= 0.0 or _since_draw >= 1.0 / max_fps:
			_since_draw = 0.0
			_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		return
	if force_redraw and is_visible_in_tree():
		_a.queue_redraw()
		if _b.visible:
			_b.queue_redraw()


## Full quality: set_quality(1, 0). Phones and browsers: set_quality(0.5, 30).
func set_quality(scale: float, fps := 0.0) -> void:
	render_scale = clampf(scale, 0.2, 1.0)
	max_fps = maxf(fps, 0.0)
	if _woods:
		_woods.set_quality(render_scale)
	_refresh_quality()


## Effective render resolution: the user's quality scale times the 3D factor.
## Above 1.0 for the 3D styles (supersampling), capped so huge displays stay
## affordable; below 1.0 when a low quality level is chosen.
func _effective_scale() -> float:
	return clampf(render_scale * _style_scale, 0.2, 2.0)


## Creates or tears down the off-screen viewport to match the current effective
## resolution and refresh cap. Called when the quality or the style changes.
func _refresh_quality() -> void:
	# the viewport can only render and the layers can only be reparented once we
	# are in the tree; defer until then (e.g. gallery tiles built detached)
	if not is_inside_tree():
		_quality_dirty = true
		return
	# off screen whenever we render at a non-native resolution (to downsample
	# for AA, or upscale for speed) or cap the refresh rate
	var reduced := not is_equal_approx(_effective_scale(), 1.0) or max_fps > 0.0
	if reduced and _vp == null:
		_vp = SubViewport.new()
		_vp.transparent_bg = false
		_vp.disable_3d = true
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		add_child(_vp)
		_view = TextureRect.new()
		_view.set_anchors_preset(PRESET_FULL_RECT)
		_view.mouse_filter = MOUSE_FILTER_IGNORE
		_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_view.stretch_mode = TextureRect.STRETCH_SCALE
		_view.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		_view.texture = _vp.get_texture()
		add_child(_view)
		for r in [_a, _b]:
			r.reparent(_vp, false)
	elif not reduced and _vp != null:
		for r in [_a, _b]:
			r.reparent(self, false)
			r.set_anchors_preset(PRESET_FULL_RECT)
		# keep the shader layers at the bottom, below the other layers
		move_child(_a, 0)
		move_child(_b, 1)
		_view.queue_free()
		_vp.queue_free()
		_vp = null
		_view = null
	_restack()
	_resize_layers()


## Keeps the layer order: shader / upscaled view at the bottom, then the woods
## 3D layer, then any picture (bg.image) layers on top.
func _restack() -> void:
	if _woods:
		move_child(_woods, -1)
	if _img:
		move_child(_img_old, -1)
		move_child(_img, -1)


func _resize_layers() -> void:
	if _vp:
		_vp.size = Vector2i(maxi(1, ceili(size.x * _effective_scale())), maxi(1, ceili(size.y * _effective_scale())))
		for r in [_a, _b]:
			r.position = Vector2.ZERO
			r.size = Vector2(_vp.size)
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


## True for the shader-raymarched 3D styles (which supersample off-screen).
## "woods" is excluded: it is drawn by the separate 3D mesh layer, not the shader.
func _is_3d_bg(bg: Dictionary) -> bool:
	var s := str(bg.get("style", "fog"))
	return s != WOODS_STYLE and TramaMoods.BG_STYLES.find(s) >= FIRST_3D_STYLE


func _style_of(d: Dictionary) -> String:
	return str(d.get("style", "fog"))


## Picks the 3D resolution factor from the current (and in-flight) style and
## rebuilds the viewport if it changed.
func _apply_style_scale() -> void:
	var is3d := _is_3d_bg(_cur) or (not _fading_to.is_empty() and _is_3d_bg(_fading_to))
	var s := STYLE_3D_SCALE if is3d else 1.0
	if is_equal_approx(s, _style_scale):
		return
	_style_scale = s
	_refresh_quality()


## duration: seconds for the change (< 0 = default FADE).
func apply(bg: Dictionary, instant := false, duration := -1.0) -> void:
	var secs := FADE if duration < 0.0 else duration
	if secs <= 0.0:
		instant = true
	if _tween and _tween.is_running():
		_tween.kill()
		# finish an interrupted cross-fade instead of leaving it half-way
		if not _fading_to.is_empty():
			_cur = _fading_to.duplicate()
			_push(_a.material, _cur, 1.0)
			_b.visible = false
	_fading_to = {}
	_apply_image(bg, 0.0 if instant else secs)
	# the mesh-rendered woods style lives on its own layer, not the shader
	if _style_of(bg) == WOODS_STYLE or _style_of(_cur) == WOODS_STYLE:
		_apply_woods(bg, instant, secs)
		return
	if _woods:
		_woods.visible = false
	_set_shader_visible(true)
	var structural: bool = _cur.is_empty() or bg.get("style") != _cur.get("style") or bg.get("overlay") != _cur.get("overlay") or bg.get("overlay2", "none") != _cur.get("overlay2", "none")
	if instant or _cur.is_empty():
		_cur = bg.duplicate()
		_push(_a.material, _cur, 1.0)
		_b.visible = false
		_apply_style_scale()
		return
	_tween = create_tween()
	if structural:
		_fading_to = bg.duplicate()
		_push(_b.material, bg, 0.0)
		_b.visible = true
		_tween.tween_method(func(w): (_b.material as ShaderMaterial).set_shader_parameter("alpha", w), 0.0, 1.0, secs)
		_tween.tween_callback(func():
			_cur = bg.duplicate()
			_fading_to = {}
			_push(_a.material, _cur, 1.0)
			_b.visible = false
			_apply_style_scale())
	else:
		var from := _cur.duplicate()
		_tween.tween_method(func(w):
			for k in bg:
				var x = from.get(k, bg[k])
				if x is float or x is int or x is Color:
					_cur[k] = lerp(x, bg[k], w)
			_push(_a.material, _cur, 1.0), 0.0, 1.0, secs).set_trans(Tween.TRANS_SINE)
	# reduce resolution as soon as a 3D style starts fading in (and restore it
	# at the end of a fade back to a 2D style, from the callback above)
	_apply_style_scale()


func _ensure_woods() -> void:
	if _woods:
		return
	_woods = WOODS.new()
	_woods.set_anchors_preset(PRESET_FULL_RECT)
	_woods.mouse_filter = MOUSE_FILTER_IGNORE
	_woods.modulate.a = 0.0
	_woods.set_quality(render_scale)
	add_child(_woods)


## Shows/hides the fragment-shader layers (used while the woods layer is up).
func _set_shader_visible(v: bool) -> void:
	_a.visible = v
	if not v:
		_b.visible = false
	if _view:
		_view.visible = v


func _tween_woods(target: float, secs: float, on_done: Callable) -> void:
	if _woods_tween and _woods_tween.is_running():
		_woods_tween.kill()
	if secs <= 0.0 or not is_inside_tree():
		_woods.modulate.a = target
		on_done.call()
		return
	_woods_tween = create_tween()
	_woods_tween.tween_property(_woods, "modulate:a", target, secs)
	_woods_tween.tween_callback(on_done)


## Transition into or out of the real-3D woods layer, cross-fading its opacity
## over whatever the shader is showing underneath.
func _apply_woods(bg: Dictionary, instant: bool, secs: float) -> void:
	_ensure_woods()
	_cur = bg.duplicate()
	if _style_of(bg) == WOODS_STYLE:
		# into woods: configure and fade the 3D layer in over the old shader
		_woods.apply_mood(bg)
		_woods.visible = true
		_apply_style_scale()  # woods isn't a shader-3D style, so this frees _vp
		_restack()
		_tween_woods(1.0, 0.0 if instant else secs, func(): _set_shader_visible(false))
	else:
		# out of woods: snap the shader to the new style, fade the 3D layer out
		_set_shader_visible(true)
		_push(_a.material, _cur, 1.0)
		_b.visible = false
		_apply_style_scale()
		_restack()
		_tween_woods(0.0, 0.0 if instant else secs, func():
			if _woods:
				_woods.visible = false)


func _push(m: ShaderMaterial, p: Dictionary, alpha: float) -> void:
	m.set_shader_parameter("style", max(0, TramaMoods.BG_STYLES.find(p.get("style", "fog"))))
	m.set_shader_parameter("overlay", max(0, TramaMoods.OVERLAYS.find(p.get("overlay", "none"))))
	m.set_shader_parameter("overlay2", max(0, TramaMoods.OVERLAYS.find(p.get("overlay2", "none"))))
	m.set_shader_parameter("color_a", p.get("a", Color.BLACK))
	m.set_shader_parameter("color_b", p.get("b", Color.BLACK))
	m.set_shader_parameter("color_c", p.get("c", Color.WHITE))
	for k in ["speed", "scale", "grain", "vignette", "overlay_amount", "overlay2_amount"]:
		m.set_shader_parameter(k, float(p.get(k, 0.0)))
	m.set_shader_parameter("alpha", alpha)
	m.set_shader_parameter("aspect", size.x / max(size.y, 1.0))
	if _vp:
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _notification(what: int) -> void:
	if what == NOTIFICATION_ENTER_TREE and _quality_dirty:
		_quality_dirty = false
		_refresh_quality.call_deferred()
	if what == NOTIFICATION_RESIZED and _vp:
		_resize_layers()
	if what == NOTIFICATION_RESIZED and _a:
		for r in [_a, _b]:
			(r.material as ShaderMaterial).set_shader_parameter("aspect", size.x / max(size.y, 1.0))

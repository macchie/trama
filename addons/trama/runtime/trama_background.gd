@tool
class_name TramaBackground
extends Control
## Procedural mood background. apply() glides numeric parameters; when the
## style or overlay changes it cross-fades a second layer on top.

const SHADER := preload("res://addons/trama/runtime/mood_background.gdshader")
const FADE := 1.8

var _a: ColorRect
var _b: ColorRect
var _cur: Dictionary = {}
var _tween: Tween
var _fading_to: Dictionary = {}
## Redraw every frame even where the screen only refreshes on change
## (the editor), so animated overlays keep moving.
var force_redraw := false


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true
	_a = _layer()
	_b = _layer()
	_b.visible = false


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


func _process(_delta: float) -> void:
	if force_redraw and is_visible_in_tree():
		_a.queue_redraw()
		if _b.visible:
			_b.queue_redraw()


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
	var structural: bool = _cur.is_empty() or bg.get("style") != _cur.get("style") or bg.get("overlay") != _cur.get("overlay") or bg.get("overlay2", "none") != _cur.get("overlay2", "none")
	if instant or _cur.is_empty():
		_cur = bg.duplicate()
		_push(_a.material, _cur, 1.0)
		_b.visible = false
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
			_b.visible = false)
	else:
		var from := _cur.duplicate()
		_tween.tween_method(func(w):
			for k in bg:
				var x = from.get(k, bg[k])
				if x is float or x is int or x is Color:
					_cur[k] = lerp(x, bg[k], w)
			_push(_a.material, _cur, 1.0), 0.0, 1.0, secs).set_trans(Tween.TRANS_SINE)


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


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _a:
		for r in [_a, _b]:
			(r.material as ShaderMaterial).set_shader_parameter("aspect", size.x / max(size.y, 1.0))

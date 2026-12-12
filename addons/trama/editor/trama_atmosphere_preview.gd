@tool
extends VBoxContainer
## Live preview of an atmosphere inside the editor: the procedural
## background plus, on demand, the whole soundscape (music, track,
## ambience, effects) through the same TramaAudioDirector the game uses.
## Only one preview plays sound at a time.

static var _playing = null  # the preview currently playing sound

var bg: TramaBackground
var _btn: Button
var _info: Label
var _dir: TramaAudioDirector
var _preset: Dictionary = {}


func _init(height := 130.0) -> void:
	bg = TramaBackground.new()
	bg.custom_minimum_size = Vector2(0, height)
	bg.force_redraw = true
	add_child(bg)
	var row := HBoxContainer.new()
	add_child(row)
	_btn = Button.new()
	_btn.toggle_mode = true
	_btn.text = "Play sound"
	_btn.tooltip_text = "Hear the music, background track, ambience and effects of this atmosphere"
	_btn.toggled.connect(_toggle)
	row.add_child(_btn)
	_info = Label.new()
	_info.modulate.a = 0.65
	_info.clip_text = true
	_info.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(_info)


func _ready() -> void:
	if _btn.has_theme_icon("AudioStreamPlayer", "EditorIcons"):
		_btn.icon = get_theme_icon("AudioStreamPlayer", "EditorIcons")
	visibility_changed.connect(func():
		if not is_visible_in_tree() and _btn.button_pressed:
			_btn.button_pressed = false)


## Shows a full preset (from TramaMoods.get_preset). Changes apply at once.
func show_preset(p: Dictionary) -> void:
	_preset = p
	bg.apply(p.get("bg", {}), true)
	if _dir:
		_dir.apply(p, 0.3)
	_update_info()


func play() -> void:
	if not _btn.button_pressed:
		_btn.button_pressed = true


func stop() -> void:
	if _btn.button_pressed:
		_btn.button_pressed = false


func play_sound(name: String) -> void:
	if _dir:
		_dir.play_sfx(name)


func _toggle(on: bool) -> void:
	if on:
		if _playing and _playing != self and is_instance_valid(_playing):
			_playing.stop()
		_playing = self
		TramaAudio.editor_acquire()
		_dir = TramaAudioDirector.new()
		_dir.editor_preview = true
		add_child(_dir)
		TramaAudioDirector.set_volumes(1.0, 1.0, 1.0)
		if not _preset.is_empty():
			_dir.apply(_preset, 0.0, true)
		_btn.text = "Stop sound"
	else:
		if _dir:
			_dir.stop_all()
			_dir.queue_free()
			_dir = null
			TramaAudio.editor_release.call_deferred()
		if _playing == self:
			_playing = null
		_btn.text = "Play sound"
	_update_info()


func _update_info() -> void:
	if _preset.is_empty():
		_info.text = ""
		return
	var parts := PackedStringArray()
	var tr: String = str(_preset.get("track", {}).get("file", ""))
	if tr != "":
		parts.append("track: " + tr.get_file())
	if not _preset.get("music", {}).get("enabled", true):
		parts.append("music off")
	var fx := []
	for k in _preset.get("fx", {}):
		if k != "sfx" and not TramaMoods.is_neutral_fx("fx." + k, _preset["fx"][k]):
			fx.append(k)
	if not fx.is_empty():
		parts.append("fx: " + ", ".join(PackedStringArray(fx)))
	_info.text = "  " + "  ·  ".join(parts)


func _exit_tree() -> void:
	if _btn and _btn.button_pressed:
		_toggle(false)

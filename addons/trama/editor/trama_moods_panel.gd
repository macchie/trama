@tool
extends VBoxContainer
## "Moods" tab: edit mood presets (background, procedural music, background
## track, ambience layers, audio effects) with a live preview. Changes to
## built-in moods are saved as differences in res://trama_moods.json; new
## moods start from any existing mood. Changed settings are marked • and
## can be reset one by one.

const Controls := preload("res://addons/trama/editor/trama_mood_controls.gd")
const Preview := preload("res://addons/trama/editor/trama_atmosphere_preview.gd")

var ed
var mood := "calm"
var overrides: Dictionary = {}   # extra tweaks shown on top (preview only)

var _picker: OptionButton
var _info: Label
var _reset_btn: Button
var _preview
var _controls: VBoxContainer
var _save_timer: Timer
var _pending: Dictionary = {}
var _new_dialog: ConfirmationDialog
var _new_name: LineEdit
var _new_base: OptionButton


func setup(editor) -> void:
	ed = editor
	size_flags_vertical = SIZE_EXPAND_FILL
	var top := HBoxContainer.new()
	add_child(top)
	_picker = OptionButton.new()
	_picker.size_flags_horizontal = SIZE_EXPAND_FILL
	_picker.item_selected.connect(func(i): show_mood(_picker.get_item_text(i)))
	top.add_child(_picker)
	var nb := Button.new()
	nb.text = "New…"
	nb.tooltip_text = "Create a mood starting from an existing one"
	nb.pressed.connect(_ask_new)
	top.add_child(nb)
	_reset_btn = Button.new()
	_reset_btn.pressed.connect(_reset_or_delete)
	top.add_child(_reset_btn)
	_info = Label.new()
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.modulate.a = 0.7
	add_child(_info)
	_preview = Preview.new(140.0)
	add_child(_preview)

	var sc := ScrollContainer.new()
	sc.size_flags_vertical = SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(sc)
	_controls = VBoxContainer.new()
	_controls.size_flags_horizontal = SIZE_EXPAND_FILL
	sc.add_child(_controls)

	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = 0.6
	_save_timer.timeout.connect(_flush_save)
	add_child(_save_timer)

	_new_dialog = ConfirmationDialog.new()
	_new_dialog.title = "New mood"
	var nv := VBoxContainer.new()
	_new_name = LineEdit.new()
	_new_name.placeholder_text = "mood name, e.g. stormy"
	nv.add_child(_new_name)
	var bl := Label.new()
	bl.text = "Start from:"
	nv.add_child(bl)
	_new_base = OptionButton.new()
	nv.add_child(_new_base)
	_new_dialog.add_child(nv)
	_new_dialog.confirmed.connect(func(): _create_mood(_new_name.text, _new_base.get_item_text(_new_base.selected), {}))
	add_child(_new_dialog)
	_fill_picker()
	show_mood("calm")


func show_mood(m: String, preview_overrides: Dictionary = {}) -> void:
	if not _pending.is_empty():
		_flush_save()
	if not TramaMoods.names().has(m):
		m = "calm"
	mood = m
	overrides = preview_overrides
	_fill_picker()
	var builtin := TramaMoods.is_builtin(m)
	_reset_btn.text = "Reset" if builtin else "Delete"
	_reset_btn.tooltip_text = "Remove this project's changes to the built-in mood" if builtin else "Delete this mood"
	var proj: Dictionary = TramaMoods.get_project_moods().get(m, {})
	_info.text = ("Built-in mood" + (" (changed in this project)" if proj.size() > 0 else "") if builtin
		else "Project mood, based on '%s'" % proj.get("extends", "calm"))
	if not overrides.is_empty():
		_info.text += " · previewing with %d scene tweak(s)" % overrides.size()
	_rebuild_controls()
	_preview.show_preset(_effective())


func play_preview() -> void:
	_preview.play()


func _fill_picker() -> void:
	_picker.clear()
	var names := TramaMoods.names()
	for n in names:
		_picker.add_item(n)
	_picker.select(max(0, names.find(mood)))


func _effective() -> Dictionary:
	var p := TramaMoods.get_preset(mood, overrides)
	for k in _pending:
		TramaMoods.set_dotted(p, k, _pending[k])
	return p


func _rebuild_controls() -> void:
	for c in _controls.get_children():
		c.queue_free()
	var base := _base_preset()
	Controls.build(_controls,
		func(k): return TramaMoods.get_dotted(_effective(), k),
		_on_value,
		func(k): return not _same(TramaMoods.get_dotted(base, k), TramaMoods.get_dotted(_effective(), k)),
		_reset_key)


## What this mood would be without the project's edits.
func _base_preset() -> Dictionary:
	if TramaMoods.is_builtin(mood):
		return TramaMoods._coerce_all(TramaMoods.deep_merge(TramaMoods.BASE, TramaMoods.BUILTIN[mood]))
	var parent: String = TramaMoods.get_project_moods().get(mood, {}).get("extends", "calm")
	return TramaMoods.get_preset(parent if parent != mood else "calm")


static func _same(a, b) -> bool:
	if a is Color and b is Color:
		return a.is_equal_approx(b)
	if (a is float or a is int) and (b is float or b is int):
		return is_equal_approx(float(a), float(b))
	return a == b


func _on_value(key: String, value) -> void:
	_pending[key] = value
	if key in ["bg.overlay", "bg.overlay2"] and value != "none":
		var amount_key: String = key + "_amount"
		if float(TramaMoods.get_dotted(_effective(), amount_key)) < 0.05:
			_pending[amount_key] = 0.5  # an overlay at 0 would be invisible
			_rebuild_controls.call_deferred()
	_save_timer.start()
	_preview.show_preset(_effective())


func _reset_key(key: String) -> void:
	_flush_save()
	var proj := TramaMoods.get_project_moods().duplicate(true)
	var entry: Dictionary = proj.get(mood, {})
	var parts := key.split(".")
	if entry.has(parts[0]):
		entry[parts[0]].erase(parts[1])
		if entry[parts[0]].is_empty():
			entry.erase(parts[0])
	if entry.is_empty() and TramaMoods.is_builtin(mood):
		proj.erase(mood)
	else:
		proj[mood] = entry
	TramaMoods.save_project_moods(proj)
	_after_save()
	_preview.show_preset(_effective())


func _flush_save() -> void:
	if _pending.is_empty():
		return
	var proj := TramaMoods.get_project_moods().duplicate(true)
	var entry: Dictionary = proj.get(mood, {})
	var base := _base_preset()
	for key in _pending:
		var parts := String(key).split(".")
		var v = _pending[key]
		if not entry.has(parts[0]):
			entry[parts[0]] = {}
		if _same(v, TramaMoods.get_dotted(base, key)):
			entry[parts[0]].erase(parts[1])
			if entry[parts[0]].is_empty():
				entry.erase(parts[0])
		else:
			entry[parts[0]][parts[1]] = TramaMoods.to_json_value(v)
	_pending.clear()
	if entry.is_empty() and TramaMoods.is_builtin(mood):
		proj.erase(mood)
	else:
		proj[mood] = entry
	TramaMoods.save_project_moods(proj)
	_after_save()


func _after_save() -> void:
	if Engine.is_editor_hint():
		EditorInterface.get_resource_filesystem().update_file(TramaMoods.PROJECT_FILE)
	ed.moods_changed()


func _ask_new() -> void:
	_new_base.clear()
	for n in TramaMoods.names():
		_new_base.add_item(n)
	_new_base.select(max(0, TramaMoods.names().find(mood)))
	_new_name.text = ""
	_new_dialog.popup_centered(Vector2i(320, 0))
	_new_name.grab_focus()


## Creates a project mood from `base` plus dotted-key tweaks. Returns its
## name ("" if the name is empty or taken).
func _create_mood(raw_name: String, base: String, tweaks: Dictionary) -> String:
	var n := raw_name.strip_edges().to_snake_case()
	if n == "" or TramaMoods.names().has(n):
		return ""
	_flush_save()
	var proj := TramaMoods.get_project_moods().duplicate(true)
	var entry: Dictionary = {"extends": base}
	for key in tweaks:
		var parts := String(key).split(".")
		if not entry.has(parts[0]):
			entry[parts[0]] = {}
		entry[parts[0]][parts[1]] = TramaMoods.to_json_value(TramaMoods.coerce(key, tweaks[key]))
	proj[n] = entry
	TramaMoods.save_project_moods(proj)
	_after_save()
	show_mood(n)
	return n


func _reset_or_delete() -> void:
	_pending.clear()
	var proj := TramaMoods.get_project_moods().duplicate(true)
	proj.erase(mood)
	TramaMoods.save_project_moods(proj)
	_after_save()
	show_mood(mood if TramaMoods.is_builtin(mood) else "calm")

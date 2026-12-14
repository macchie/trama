@tool
extends EditorPlugin
## Trama's editor lives in Godot's main screen ("Trama" tab), or in its own
## window ("Window" button in Trama's toolbar): the same editor, moved, with
## the node graph, the side panel and the toolbar, and nothing else of Godot.
## The window remembers its size and position, and whether it was open, for
## this project. Closing it brings the editor back to the main screen.

const TramaEditorScript := preload("res://addons/trama/editor/trama_editor.gd")
const META := "trama"

var _editor: Control
var _window: Window
var _placeholder: Control
var _tab_visible := false


func _enter_tree() -> void:
	_editor = TramaEditorScript.new()
	_editor.name = "TramaEditor"
	_editor.undo_redo = get_undo_redo()
	EditorInterface.get_editor_main_screen().add_child(_editor)
	_editor.float_toggled.connect(func(): _set_floating(_window == null))
	_editor.title_changed.connect(func(t):
		if _window:
			_window.title = t)
	_build_placeholder()
	_make_visible(false)
	if EditorInterface.get_editor_settings().get_project_metadata(META, "floating", false):
		_set_floating.call_deferred(true)


func _exit_tree() -> void:
	if _window:
		_save_window_rect()
		_window.queue_free()
		_window = null
	if _placeholder:
		_placeholder.queue_free()
		_placeholder = null
	if _editor:
		_editor.queue_free()
		_editor = null


func _has_main_screen() -> bool:
	return true


func _make_visible(visible: bool) -> void:
	_tab_visible = visible
	if _window:
		_placeholder.visible = visible
		if visible:
			_window.grab_focus()
	elif _editor:
		_editor.visible = visible


func _get_plugin_name() -> String:
	return "Trama"


func _get_plugin_icon() -> Texture2D:
	return EditorInterface.get_editor_theme().get_icon("GraphEdit", "EditorIcons")


func _handles(object: Object) -> bool:
	return object is JSON and object.data is Dictionary and object.data.get("format", "") == TramaStory.FORMAT


func _edit(object: Object) -> void:
	if object is JSON and _editor and object.resource_path != "":
		_editor.open_story(object.resource_path)
		if _window:
			_window.grab_focus()


func _save_external_data() -> void:
	if _editor:
		_editor.save_if_possible()


# --- own window ---------------------------------------------------------------------------

## Moves the editor into its own window (on) or back into the main screen.
func _set_floating(on: bool) -> void:
	if on == (_window != null) or _editor == null:
		return
	var es := EditorInterface.get_editor_settings()
	es.set_project_metadata(META, "floating", on)
	if on:
		var scale := EditorInterface.get_editor_scale()
		_window = Window.new()
		_window.title = "Trama"
		_window.theme = EditorInterface.get_editor_theme()
		_window.min_size = Vector2i(Vector2(720, 480) * scale)
		_window.wrap_controls = false
		_window.transient = false
		_window.exclusive = false
		_window.close_requested.connect(func(): _set_floating.call_deferred(false))
		var bg := Panel.new()
		bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bg.add_theme_stylebox_override("panel", EditorInterface.get_editor_theme().get_stylebox("Background", "EditorStyles"))
		_window.add_child(bg)
		var margin := MarginContainer.new()
		margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		for side in ["left", "right", "top", "bottom"]:
			margin.add_theme_constant_override("margin_" + side, int(6 * scale))
		_window.add_child(margin)
		EditorInterface.get_base_control().add_child(_window)
		_editor.reparent(margin, false)
		_editor.visible = true
		_editor.floating = true
		_editor._update_path_label()
		var rect: Rect2i = es.get_project_metadata(META, "window_rect", Rect2i())
		if rect.size.x > 0 and _rect_on_screen(rect):
			_window.position = rect.position
			_window.size = rect.size
			_window.show()
		else:
			_window.popup_centered_ratio(0.8)
		_placeholder.visible = _tab_visible
	else:
		_save_window_rect()
		_editor.floating = false
		_editor.reparent(EditorInterface.get_editor_main_screen(), false)
		_editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_editor.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_window.queue_free()
		_window = null
		_placeholder.visible = false
		_editor.visible = _tab_visible


func _save_window_rect() -> void:
	if _window:
		EditorInterface.get_editor_settings().set_project_metadata(META, "window_rect",
			Rect2i(_window.position, _window.size))


## True if most of the rect is on one of the screens (monitors can change).
func _rect_on_screen(rect: Rect2i) -> bool:
	for i in DisplayServer.get_screen_count():
		var screen := Rect2i(DisplayServer.screen_get_position(i), DisplayServer.screen_get_size(i))
		if screen.intersection(rect).get_area() > rect.get_area() / 2:
			return true
	return false


## Shown in the "Trama" tab while the editor is in its own window.
func _build_placeholder() -> void:
	_placeholder = CenterContainer.new()
	_placeholder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_placeholder.visible = false
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	_placeholder.add_child(v)
	var l := Label.new()
	l.text = "Trama is open in its own window."
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 8)
	v.add_child(h)
	var show_btn := Button.new()
	show_btn.text = "Show Window"
	show_btn.pressed.connect(func():
		if _window:
			_window.grab_focus())
	h.add_child(show_btn)
	var dock := Button.new()
	dock.text = "Dock Here"
	dock.pressed.connect(func(): _set_floating(false))
	h.add_child(dock)
	EditorInterface.get_editor_main_screen().add_child(_placeholder)

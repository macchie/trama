@tool
extends RefCounted
## Builds editor controls for atmosphere parameters straight from
## TramaMoods.SCHEMA: sliders with exact number fields, option pickers,
## colour pickers, checkboxes and audio file pickers. Sections fold;
## changed values are marked and can be reset one by one.
##
##   build(parent, get_value(key), set_value(key, value),
##         is_changed(key) = optional, reset(key) = optional, sections = all)

static var _open := {"bg": true, "music": false, "track": true, "ambience": false, "ambience2": false, "fx": false}
const NOTE_NAMES := ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]


static func build(parent: Control, get_value: Callable, set_value: Callable,
		is_changed := Callable(), reset := Callable(), sections: Array = TramaMoods.SECTIONS) -> void:
	for section in sections:
		var keys := TramaMoods.SCHEMA.keys().filter(func(k): return k.begins_with(section + "."))
		var changed := 0
		if is_changed.is_valid():
			for k in keys:
				if is_changed.call(k):
					changed += 1
		var head := Button.new()
		head.flat = true
		head.alignment = HORIZONTAL_ALIGNMENT_LEFT
		head.add_theme_font_size_override("font_size", 14)
		var title: String = TramaMoods.SECTION_LABELS.get(section, section)
		head.text = ("▾ " if _open.get(section, false) else "▸ ") + title + ("   • %d changed" % changed if changed > 0 else "")
		parent.add_child(head)
		var grid := GridContainer.new()
		grid.columns = 3
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.visible = _open.get(section, false)
		parent.add_child(grid)
		head.pressed.connect(func():
			_open[section] = not _open.get(section, false)
			grid.visible = _open[section]
			head.text = ("▾ " if _open[section] else "▸ ") + head.text.substr(2))
		for key in keys:
			_row(grid, key, get_value, set_value, is_changed, reset)


static func _row(grid: GridContainer, key: String, get_value: Callable, set_value: Callable, is_changed: Callable, reset: Callable) -> void:
	var sch: Dictionary = TramaMoods.SCHEMA[key]
	var l := Label.new()
	l.text = sch.get("label", key)
	l.tooltip_text = "%s\n\n%s" % [key, sch.get("help", "")]
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	l.custom_minimum_size.x = 120
	grid.add_child(l)
	var reset_btn := Button.new()
	reset_btn.text = "↺"
	reset_btn.flat = true
	reset_btn.tooltip_text = "Reset to the mood's value"
	var refresh_mark := func():
		var ch: bool = is_changed.is_valid() and is_changed.call(key)
		l.text = sch.get("label", key) + (" •" if ch else "")
		reset_btn.modulate.a = 1.0 if ch and reset.is_valid() else 0.0
		reset_btn.disabled = not (ch and reset.is_valid())
	var setter := func(v):
		set_value.call(key, v)
		refresh_mark.call()
	var c := _control(key, get_value.call(key), setter)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.tooltip_text = sch.get("help", "")
	grid.add_child(c)
	reset_btn.pressed.connect(func():
		reset.call(key)
		_set_control(c, key, get_value.call(key))
		refresh_mark.call())
	grid.add_child(reset_btn)
	refresh_mark.call()


static func _control(key: String, value, setter: Callable) -> Control:
	var sch: Dictionary = TramaMoods.SCHEMA[key]
	match sch["type"]:
		"enum":
			var ob := OptionButton.new()
			var opts: Array = sch["options"]
			for o in opts:
				ob.add_item(str(o))
			ob.select(max(0, opts.find(value)))
			ob.item_selected.connect(func(i): setter.call(opts[i]))
			ob.set_meta("kind", "enum")
			return ob
		"color":
			var cp := ColorPickerButton.new()
			cp.color = value if value is Color else Color(str(value))
			cp.edit_alpha = false
			cp.custom_minimum_size.y = 24
			cp.color_changed.connect(func(col): setter.call(col))
			cp.set_meta("kind", "color")
			return cp
		"bool":
			var cb := CheckBox.new()
			cb.button_pressed = true if value else false
			cb.toggled.connect(func(on): setter.call(on))
			cb.set_meta("kind", "bool")
			return cb
		"file":
			return _file_control(str(value), setter)
		"image":
			return _file_control(str(value), setter, TramaMoods.IMAGE_EXTENSIONS, "res://art/street.png", "Choose a picture (png, jpg, webp, svg)", "No picture")
	# numbers: slider + exact field
	var h := HBoxContainer.new()
	h.set_meta("kind", "number")
	var s := HSlider.new()
	s.min_value = sch["min"]
	s.max_value = sch["max"]
	s.step = sch["step"]
	s.value = float(value)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.custom_minimum_size.x = 90
	var sb := SpinBox.new()
	sb.min_value = sch["min"]
	sb.max_value = sch["max"]
	sb.step = sch["step"]
	sb.value = float(value)
	sb.custom_minimum_size.x = 78
	sb.select_all_on_focus = true
	if key == "music.root":
		sb.suffix = _note(int(value))
	var syncing := [false]
	var emit := func(x: float):
		if syncing[0]:
			return
		syncing[0] = true
		s.value = x
		sb.value = x
		if key == "music.root":
			sb.suffix = _note(int(x))
		syncing[0] = false
		setter.call(int(x) if sch["type"] == "int" else x)
	s.value_changed.connect(emit)
	sb.value_changed.connect(emit)
	h.add_child(s)
	h.add_child(sb)
	return h


static func _file_control(value: String, setter: Callable, exts: Array = TramaMoods.AUDIO_EXTENSIONS,
		placeholder := "res://music/theme.ogg or a sound name", tip := "Choose an audio file (ogg, mp3, wav)",
		clear_tip := "No track") -> HBoxContainer:
	var h := HBoxContainer.new()
	h.set_meta("kind", "file")
	var le := LineEdit.new()
	le.text = value
	le.placeholder_text = placeholder
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	le.text_submitted.connect(func(t): setter.call(t.strip_edges()))
	le.focus_exited.connect(func(): setter.call(le.text.strip_edges()))
	h.add_child(le)
	var pick := Button.new()
	pick.text = "…"
	pick.tooltip_text = tip
	pick.pressed.connect(func():
		var dlg := EditorFileDialog.new()
		dlg.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
		dlg.access = EditorFileDialog.ACCESS_RESOURCES
		for ext in exts:
			dlg.add_filter("*." + ext)
		dlg.file_selected.connect(func(p):
			le.text = p
			setter.call(p)
			dlg.queue_free())
		dlg.canceled.connect(dlg.queue_free)
		h.add_child(dlg)
		dlg.popup_centered_ratio(0.6))
	h.add_child(pick)
	var clear := Button.new()
	clear.text = "✕"
	clear.flat = true
	clear.tooltip_text = clear_tip
	clear.pressed.connect(func():
		le.text = ""
		setter.call(""))
	h.add_child(clear)
	return h


## Updates a control built by _control without emitting changes.
static func _set_control(c: Control, key: String, value) -> void:
	match c.get_meta("kind", ""):
		"enum":
			c.set_block_signals(true)
			c.select(max(0, TramaMoods.SCHEMA[key]["options"].find(value)))
			c.set_block_signals(false)
		"color":
			c.color = value if value is Color else Color(str(value))
		"bool":
			c.set_pressed_no_signal(true if value else false)
		"file":
			(c.get_child(0) as LineEdit).text = str(value)
		"number":
			for ch in c.get_children():
				ch.set_block_signals(true)
				ch.value = float(value)
				ch.set_block_signals(false)


static func _note(n: int) -> String:
	return " (%s%d)" % [NOTE_NAMES[n % 12], n / 12 - 1]

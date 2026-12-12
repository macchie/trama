@tool
extends VBoxContainer
## "Sounds" tab: preview the built-in procedural sounds and register your
## own audio files under short names, usable as "@sfx name" or
## "@track name" in scene text and in the Atmosphere "track" field.
## Saved in res://trama_moods.json ("sounds").

const Controls := preload("res://addons/trama/editor/trama_mood_controls.gd")

var ed
var _sfx: TramaSfx
var _list: VBoxContainer
var _save_timer: Timer
var _sounds: Dictionary = {}
var _stop_timer: Timer


func setup(editor) -> void:
	ed = editor
	size_flags_vertical = SIZE_EXPAND_FILL
	var info := Label.new()
	info.text = "Play a sound in a scene with  @sfx name  (optional volume and pitch: @sfx thunder 0.8 1.2). Your own files can also be background music:  @track name  or the Atmosphere File field."
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.modulate.a = 0.7
	add_child(info)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(sc)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = SIZE_EXPAND_FILL
	sc.add_child(_list)
	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = 0.5
	_save_timer.timeout.connect(_save)
	add_child(_save_timer)
	_stop_timer = Timer.new()
	_stop_timer.one_shot = true
	_stop_timer.wait_time = 6.0
	_stop_timer.timeout.connect(_release_audio)
	add_child(_stop_timer)
	visibility_changed.connect(func():
		if is_visible_in_tree():
			refresh()
		else:
			_release_audio())


func refresh() -> void:
	for c in _list.get_children():
		c.queue_free()
	_sounds = TramaMoods.get_sounds().duplicate()
	_list.add_child(_heading("YOUR SOUNDS"))
	if _sounds.is_empty():
		_list.add_child(_note("None yet. Add a name and pick an ogg, mp3 or wav file."))
	for name in _sounds.keys():
		_list.add_child(_custom_row(name))
	var add := Button.new()
	add.text = "+ Add sound"
	add.pressed.connect(func():
		var n := "sound_%d" % (_sounds.size() + 1)
		while _sounds.has(n):
			n += "_"
		_sounds[n] = ""
		_save()
		refresh())
	_list.add_child(add)
	_list.add_child(_heading("BUILT-IN SOUNDS (generated, no files needed)"))
	for name in TramaSoundLibrary.names():
		var h := HBoxContainer.new()
		h.add_child(_play_button(name))
		var l := Label.new()
		l.text = name
		l.custom_minimum_size.x = 120
		h.add_child(l)
		var d := Label.new()
		d.text = TramaSoundLibrary.describe(name)
		d.modulate.a = 0.65
		d.clip_text = true
		d.size_flags_horizontal = SIZE_EXPAND_FILL
		h.add_child(d)
		_list.add_child(h)


func _custom_row(name: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	var current := [name]
	var nm := LineEdit.new()
	nm.text = name
	nm.custom_minimum_size.x = 110
	nm.tooltip_text = "Short name to use in scene text: @sfx %s" % name
	nm.text_changed.connect(func(t):
		var clean: String = str(t).strip_edges().replace(" ", "_")
		if clean == "" or clean == current[0] or _sounds.has(clean) or TramaSoundLibrary.has(clean):
			nm.modulate = Color(1, 0.6, 0.6) if clean != current[0] else Color.WHITE
			return
		nm.modulate = Color.WHITE
		_sounds[clean] = _sounds[current[0]]
		_sounds.erase(current[0])
		current[0] = clean
		_save_timer.start())
	h.add_child(nm)
	var file := Controls._file_control(str(_sounds[name]), func(p):
		_sounds[current[0]] = p
		_save_timer.start())
	file.size_flags_horizontal = SIZE_EXPAND_FILL
	h.add_child(file)
	var play := Button.new()
	play.text = "▶"
	play.tooltip_text = "Preview"
	play.pressed.connect(func(): _play(current[0]))
	h.add_child(play)
	var del := Button.new()
	del.text = "✕"
	del.flat = true
	del.pressed.connect(func():
		_sounds.erase(current[0])
		_save()
		refresh.call_deferred())
	h.add_child(del)
	return h


func _play_button(name: String) -> Button:
	var b := Button.new()
	b.text = "▶"
	b.tooltip_text = "Preview '%s'" % name
	b.pressed.connect(func(): _play(name))
	return b


func _play(name: String) -> void:
	if _sfx == null:
		TramaAudio.editor_acquire()
		_sfx = TramaSfx.new()
		_sfx.editor_preview = true
		add_child(_sfx)
	TramaAudio.set_bus_volume(TramaAudio.BUS_SFX, 1.0)
	if not _sfx.play(name):
		ed._set_status("Can't play '%s': no file chosen or the file doesn't exist." % name)
	_stop_timer.start()


func _release_audio() -> void:
	if _sfx:
		_sfx.queue_free()
		_sfx = null
		TramaAudio.editor_release.call_deferred()


func _save() -> void:
	var clean := {}
	for k in _sounds:
		clean[k] = _sounds[k]
	TramaMoods.save_sounds(clean)
	if Engine.is_editor_hint():
		EditorInterface.get_resource_filesystem().update_file(TramaMoods.PROJECT_FILE)
	ed.story_changed.emit()
	ed._validate_timer.start()


func _heading(t: String) -> Label:
	var l := Label.new()
	l.text = t
	l.modulate.a = 0.6
	return l


func _note(t: String) -> Label:
	var l := Label.new()
	l.text = t
	l.modulate.a = 0.55
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

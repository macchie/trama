@tool
extends VBoxContainer
## "Preview" tab: plays the story inside the editor (unsaved changes
## included), with a live variable watch, start values, and coverage
## highlighting of visited nodes on the canvas.

var ed
var runner: TramaRunner
var start_values: Dictionary = {}

var _log: RichTextLabel
var _choices: VBoxContainer
var _next_btn: Button
var _watch: Label
var _values_box: GridContainer
var _values_wrap: VBoxContainer
var _use_for_play: CheckBox
var _waiting_line := false
var _sound: CheckBox
var _dir: TramaAudioDirector
var _prev_vars := {}
var _live: CheckBox
var _reload_timer: Timer
## Where the current scene (or choice) began, and the variables at that moment:
## a live reload replays from here.
var _entry_node := ""
var _entry_vars := {}


func setup(editor) -> void:
	ed = editor
	size_flags_vertical = SIZE_EXPAND_FILL
	var bar := HBoxContainer.new()
	add_child(bar)
	bar.add_child(_btn("Restart", "Play", func(): _start("")))
	bar.add_child(_btn("From Selected", "PlayStart", func():
		var sel: Array = ed.selected_ids()
		_start(sel[0] if not sel.is_empty() else "")))
	bar.add_child(_btn("To Next Choice", "PlayRemote", _skip_to_choice))
	bar.add_child(_btn("Stop", "Stop", _stop))
	_sound = CheckBox.new()
	_sound.text = "Sound"
	_sound.tooltip_text = "Play the music, background track, ambience, effects and @sfx cues while previewing"
	_sound.toggled.connect(func(on):
		if on and runner:
			_ensure_audio()
			_dir.apply(TramaMoods.get_preset(runner.mood, runner.mood_override), 0.0, true)
		elif not on:
			_release_audio())
	bar.add_child(_sound)
	_live = CheckBox.new()
	_live.text = "Live"
	_live.button_pressed = true
	_live.tooltip_text = "When you edit the story, replay the current scene with the same variables"
	bar.add_child(_live)
	_reload_timer = Timer.new()
	_reload_timer.one_shot = true
	_reload_timer.wait_time = 0.8
	_reload_timer.timeout.connect(_live_reload)
	add_child(_reload_timer)
	ed.story_changed.connect(func():
		if runner and not runner.finished and _live.button_pressed:
			_reload_timer.start())

	var toggle := Button.new()
	toggle.text = "Start values ▸"
	toggle.flat = true
	toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT
	add_child(toggle)
	_values_wrap = VBoxContainer.new()
	_values_wrap.visible = false
	add_child(_values_wrap)
	toggle.pressed.connect(func():
		_values_wrap.visible = not _values_wrap.visible
		toggle.text = "Start values ▾" if _values_wrap.visible else "Start values ▸"
		if _values_wrap.visible:
			_build_values())
	_values_box = GridContainer.new()
	_values_box.columns = 2
	_values_wrap.add_child(_values_box)
	_use_for_play = CheckBox.new()
	_use_for_play.text = "Also use these values for the Play buttons"
	_use_for_play.toggled.connect(func(_on): _sync_launch())
	_values_wrap.add_child(_use_for_play)
	var reset := Button.new()
	reset.text = "Reset to defaults"
	reset.pressed.connect(func():
		start_values = {}
		_build_values()
		_sync_launch())
	_values_wrap.add_child(reset)

	_log = RichTextLabel.new()
	_log.bbcode_enabled = true
	_log.scroll_following = true
	_log.selection_enabled = true
	_log.size_flags_vertical = SIZE_EXPAND_FILL
	_log.custom_minimum_size.y = 220
	add_child(_log)
	_choices = VBoxContainer.new()
	add_child(_choices)
	_next_btn = Button.new()
	_next_btn.text = "Continue ▸"
	_next_btn.disabled = true
	_next_btn.pressed.connect(_advance)
	add_child(_next_btn)
	var wl := Label.new()
	wl.text = "VARIABLES"
	wl.modulate.a = 0.6
	add_child(wl)
	_watch = Label.new()
	_watch.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_watch)
	_log.text = "[i]Press Restart to play the story here. Unsaved changes are included. Visited nodes get a green ✓, the current one a yellow ▶.[/i]"


func _btn(text: String, icon: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.flat = true
	if has_theme_icon(icon, "EditorIcons"):
		b.icon = get_theme_icon(icon, "EditorIcons")
	b.pressed.connect(func(): cb.call())
	return b


## ▶ on a node.
func start_from(id: String) -> void:
	_start(id)


func _start(from_id: String, values = null, keep_log := false) -> void:
	runner = TramaRunner.new(ed.story)
	runner.translate = false
	runner.scene_entered.connect(func(id, title):
		_entry_node = id
		_entry_vars = runner.vars.duplicate(true)
		if title != "":
			_log.append_text("\n[color=#8899aa]— %s —[/color]\n" % title))
	runner.line_shown.connect(_on_line)
	runner.choices_shown.connect(func(p, o):
		if runner.cur == ed.story or runner.cur.path == ed.story.path:
			_entry_node = runner.current
			_entry_vars = runner.vars.duplicate(true)
		_on_choices(p, o))
	runner.mood_changed.connect(func(m, ov):
		if _sound.button_pressed:
			_ensure_audio()
			_dir.apply(TramaMoods.get_preset(m, ov), runner.fade)
		_log.append_text("[color=#777777][mood: %s%s][/color]\n" % [m, " +%d overrides" % ov.size() if not ov.is_empty() else ""]))
	runner.command.connect(func(n, a):
		if n == "sfx" and _dir:
			var w: PackedStringArray = str(a).split(" ", false)
			if not w.is_empty():
				_dir.play_sfx(w[0], w[1].to_float() if w.size() > 1 and w[1].is_valid_float() else 1.0)
		_log.append_text("[color=#777777][@%s %s][/color]\n" % [n, a]))
	runner.ended.connect(_on_end)
	runner.failed.connect(func(m):
		_log.append_text("\n[color=#ff7070]Error: %s[/color]\n" % m)
		_next_btn.disabled = true)
	if not keep_log:
		_log.clear()
	_clear_choices()
	_prev_vars = {}
	_entry_node = from_id
	_entry_vars = {}
	runner.start(from_id, start_values if values == null else values)
	_update()


func _live_reload() -> void:
	if runner == null or runner.finished or _entry_node == "" or not ed.story.nodes.has(_entry_node):
		return
	_log.append_text("\n[color=#e0c060]✎ edited: replaying %s[/color]\n" % _entry_node)
	var node := _entry_node
	var vals := _entry_vars.duplicate(true) if not _entry_vars.is_empty() else start_values
	_start(node, vals, true)


## Called when another story is opened: forget the old run silently.
func reset() -> void:
	_release_audio()
	runner = null
	_waiting_line = false
	_clear_choices()
	_next_btn.disabled = true
	_watch.text = ""
	_log.text = "[i]Press Restart to play the story here. Unsaved changes are included. Visited nodes get a green ✓, the current one a yellow ▶.[/i]"


func _ensure_audio() -> void:
	if _dir == null:
		TramaAudio.editor_acquire()
		_dir = TramaAudioDirector.new()
		_dir.editor_preview = true
		add_child(_dir)
		TramaAudioDirector.set_volumes(1.0, 1.0, 1.0)


func _release_audio() -> void:
	if _dir:
		_dir.stop_all()
		_dir.queue_free()
		_dir = null
		TramaAudio.editor_release.call_deferred()


func _stop() -> void:
	_release_audio()
	runner = null
	_clear_choices()
	_next_btn.disabled = true
	ed.clear_coverage()
	_log.append_text("\n[color=#777777](stopped)[/color]")


func _advance() -> void:
	if runner and _waiting_line:
		_waiting_line = false
		runner.advance()
		_update()


func _skip_to_choice() -> void:
	if runner == null:
		_start("")
	var guard := 0
	while runner and _waiting_line and guard < 500:
		guard += 1
		_advance()


func _on_line(speaker: String, text: String, _id: String) -> void:
	_waiting_line = true
	_next_btn.disabled = false
	if speaker != "":
		_log.append_text("[b][color=#7cc8ff]%s[/color][/b]  %s\n" % [speaker, text])
	else:
		_log.append_text("%s\n" % text)


func _on_choices(prompt: String, options: Array) -> void:
	_waiting_line = false
	_next_btn.disabled = true
	if prompt != "":
		_log.append_text("[i]%s[/i]\n" % prompt)
	_clear_choices()
	for o in options:
		var b := Button.new()
		b.text = o["text"]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(func():
			_log.append_text("[color=#ffb060]▸ %s[/color]\n" % o["text"])
			_clear_choices()
			runner.choose(o["index"])
			_update())
		_choices.add_child(b)


func _on_end(_id: String, title: String, text: String) -> void:
	_waiting_line = false
	_next_btn.disabled = true
	_clear_choices()
	_log.append_text("\n[b][color=#ff8a8a]ENDING: %s[/color][/b]\n%s\n" % [title, text])


func _update() -> void:
	if runner == null:
		return
	var parts := PackedStringArray()
	var keys := runner.vars.keys()
	keys.sort()
	for k in keys:
		var v = runner.vars[k]
		var changed: bool = _prev_vars.has(k) and _prev_vars[k] != v
		parts.append(("● " if changed else "") + "%s = %s" % [k, TramaScript.literal(v)])
	_prev_vars = runner.vars.duplicate()
	_watch.text = "\n".join(parts) if not parts.is_empty() else "(no variables)"
	var visited := {}
	var prefix: String = ed.story.path + ":"
	for k in runner.visited:
		if k.begins_with(prefix):
			visited[k.substr(prefix.length())] = true
	var here := runner.current if runner.cur == ed.story else ""
	ed.set_coverage(visited, here)


func _clear_choices() -> void:
	for c in _choices.get_children():
		c.queue_free()


func _build_values() -> void:
	for c in _values_box.get_children():
		c.queue_free()
	var defaults: Dictionary = ed.story.get_default_vars()
	for v in ed.story.variables:
		var n: String = v["name"]
		var l := Label.new()
		l.text = n
		_values_box.add_child(l)
		var cur = start_values.get(n, defaults.get(n))
		var field: Control
		match v["type"]:
			"bool":
				var cb := CheckBox.new()
				cb.button_pressed = cur
				cb.toggled.connect(func(on): _set_value(n, on))
				field = cb
			"int", "float":
				var sb := SpinBox.new()
				sb.allow_greater = true
				sb.allow_lesser = true
				sb.step = 1.0 if v["type"] == "int" else 0.01
				sb.value = cur
				sb.value_changed.connect(func(x): _set_value(n, TramaStory.coerce(x, v["type"])))
				field = sb
			_:
				var le := LineEdit.new()
				le.text = str(cur)
				le.text_changed.connect(func(t): _set_value(n, t))
				field = le
		field.size_flags_horizontal = SIZE_EXPAND_FILL
		_values_box.add_child(field)


func _set_value(n: String, v) -> void:
	start_values[n] = v
	_sync_launch()


func _sync_launch() -> void:
	if _use_for_play.button_pressed and not start_values.is_empty():
		ed.launch_options["vars"] = start_values.duplicate()
	else:
		ed.launch_options.erase("vars")

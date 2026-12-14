class_name TramaPlayer
extends Control
## Complete, ready-to-ship front-end for a Trama story. Drop it in a scene
## and set story_path. Includes: title screen, typewriter text with
## character colours and voice blips, choices (optionally timed), history,
## rewind, skip-read, auto mode, save slots, settings, text-to-speech,
## procedural background/music/ambience/sfx and an endings counter.
##
## Keys: Click/Space/Enter advance · Wheel up/Backspace rewind · Wheel down
## advance · H history · A auto · Ctrl (hold) skip · F5 quick save ·
## F9 quick load · Esc menu.  Gamepad: A advance, B/Start menu.
##
## Line commands handled here: @wait 1.5 · @shake [strength] ·
## @flash [#color] · @fade out|in [seconds] · @chapter Title · @clear

# Saves, slots, endings, read lines and settings live in TramaSaves.
const DEBUG_PATH := "res://.godot/trama_debug.json"
const SLOT_COUNT := 6
const MAX_REWIND := 200

## Interface translations, picked by the language chosen in Settings or, by
## default, the story's language. Add languages here, or override single
## strings with the ui_strings property.
const UI := {
	"it": {
		"Continue": "Continua", "New Game": "Nuova partita", "Load": "Carica",
		"Settings": "Impostazioni", "Quit": "Esci", "Back": "Indietro", "History": "Cronologia",
		"Auto": "Auto", "Skip": "Salta", "Save": "Salva", "Menu": "Menu",
		"Back to title": "Torna al titolo", "Paused": "Pausa", "Resume": "Riprendi",
		"Title screen": "Schermata iniziale", "Save game": "Salva partita", "Load game": "Carica partita",
		"Slot %d": "Slot %d", "(empty)": "(vuoto)", "Quick save  ·  %s": "Salvataggio rapido  ·  %s",
		"Close": "Chiudi", "Nothing yet.": "Ancora niente.", "Quick saved": "Salvataggio rapido fatto",
		"Saved to slot %d": "Salvato nello slot %d", "Endings discovered: %d / %d": "Finali scoperti: %d / %d",
		"ENDING  ·  %d / %d discovered": "FINALE  ·  %d / %d scoperti", "THE END": "FINE", "The End": "Fine",
		"Text speed": "Velocità del testo", "Text size": "Dimensione del testo", "Auto speed": "Velocità auto",
		"Music volume": "Volume musica", "Ambience volume": "Volume ambiente", "Effects volume": "Volume effetti",
		"Typing sounds": "Suoni di battitura", "Skip unread text too": "Salta anche il testo non letto",
		"Solid text box (high contrast)": "Riquadro pieno (alto contrasto)",
		"Read text aloud": "Leggi il testo ad alta voce", " (no voices found)": " (nessuna voce trovata)",
		"Fullscreen": "Schermo intero", "Language": "Lingua", "(default)": "(predefinita)", "Error": "Errore",
		"Library": "Biblioteca", "Back to library": "Torna alla biblioteca", "Credits": "Titoli di coda",
	},
}

## Emitted when the player picks "Library" (only shown with exit_button on).
## TramaLibrary listens to it to close the story and show the shelf again.
signal exit_requested

@export_file("*.json") var story_path: String = ""
@export var show_title_screen := true
## Shows a "Library" button on the title screen, in the pause menu and on
## the ending screen, which emits exit_requested (instead of "Quit").
@export var exit_button := false
## Skip the title screen and continue the saved game, if there is one
## (used by TramaLibrary's "Resume").
@export var resume_on_open := false
@export_range(0, 300) var chars_per_second := 45.0
@export var text_size := 24
## Optional overrides for interface strings, e.g. {"New Game": "Inizia"}.
@export var ui_strings: Dictionary = {}
@export_group("Screen")
## Adapts the window and the layout to the screen: base resolution per
## device class and orientation, safe areas (notches), narrow layouts.
## Turn off if your own project manages the window and stretch settings.
@export var responsive := true
## Force a layout class (handy to preview the phone layout on desktop).
@export_enum("Auto", "Desktop", "Mobile") var device_class := 0
@export_group("Look")
## Optional Theme for every control (fonts, buttons, panels).
@export var custom_theme: Theme
@export var box_color := Color(0, 0, 0, 0.55)
## Procedural background quality. Auto: Full on desktop, Balanced on phones
## and in browsers. Balanced draws it at 75% resolution, 30 fps (about 40%
## cheaper); Low at 50%, 24 fps (about 70% cheaper, thin rain looks dotted).
@export_enum("Auto", "Full", "Balanced", "Low") var background_quality := 0
@export_group("Audio")
@export var music_enabled := true
@export var ambience_enabled := true
@export var sfx_enabled := true
@export var typing_blips := true
@export_range(0, 1) var music_volume := 0.8
@export_range(0, 1) var ambience_volume := 0.8
@export_range(0, 1) var sfx_volume := 0.8

var story: TramaStory
var runner: TramaRunner
## Plays the soundscape (procedural music, background track, ambience,
## audio effects, sound effects).
var audio: TramaAudioDirector
var sfx: TramaSfx
var settings := {}

var _state := ""          # title | line | choice | end | error
var _queue: Array = []    # runner events waiting to be shown
var _blocked := ""        # "" | wait | chapter | fade
var _wait_left := 0.0
var _typing := false
var _typed := 0.0
var _blip_count := 0
var _blip_note := 0
var _auto := false
var _auto_wait := 0.0
var _skip := false
var _skip_wait := 0.0
var _cur_line_read := false
var _choice_timer := 0.0
var _choice_timeout := 0.0
var _choice_default := -1
var _read: Dictionary = {}
var _rewind: Array = []   # [{state, log}]
var _log: Array = []      # [{speaker, text, color}]
var _rewinding := false
var _quick_menu: HBoxContainer
var _ui := {"w": 1280.0, "h": 720.0, "compact": false, "portrait": false, "margin": 64.0,
	"button_w": 280.0, "choice_w": 520.0, "ins": Vector4.ZERO}
var _choices_center: Control
var _choices_scroll: ScrollContainer
var _overlay_scroll: ScrollContainer
var _overlay_box: VBoxContainer

var _bg: TramaBackground
var _title_layer: Control
var _stage_layer: Control  # portraits (@show / @hide)
var _portraits: Dictionary = {}  # character id -> TextureRect
var _stage: Dictionary = {}  # what the runner says is on stage
var _game_layer: Control
var _end_layer: Control
var _overlay: Control
var _title_label: Label
var _endings_label: Label
var _continue_btn: Button
var _scene_label: Label
var _box: PanelContainer
var _box_style: StyleBoxFlat
var _speaker: Label
var _body: RichTextLabel
var _next_hint: Label
var _choices: VBoxContainer
var _timer_bar: ProgressBar
var _end_kicker: Label
var _end_title: Label
var _end_text: Label
var _flash: ColorRect
var _fade: ColorRect
var _chapter: Label
var _auto_btn: Button
var _credits_layer: Control
var _credits_box: VBoxContainer
var _credits_tween: Tween
var _credits_from := ""
var _credits_title_btn: Button
var _credits_end_btn: Button
var _skip_btn: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_load_settings()
	_read = TramaSaves.read_lines()

	var debug_start := ""
	var debug_vars := {}
	if OS.has_feature("editor") and FileAccess.file_exists(DEBUG_PATH):
		var dbg = JSON.parse_string(FileAccess.get_file_as_string(DEBUG_PATH))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(DEBUG_PATH))
		if dbg is Dictionary:
			story_path = dbg.get("story", story_path)
			debug_start = dbg.get("start", "")
			debug_vars = dbg.get("vars", {})
			if debug_start == "":
				debug_start = "<start>"
	story = TramaStory.load_file(story_path) if story_path != "" else null

	_configure_window()
	_build_ui()  # after loading: the interface follows the story's language
	resized.connect(_apply_layout)
	get_viewport().size_changed.connect(_on_viewport_resized)
	_apply_layout.call_deferred()
	_setup_audio()
	_apply_settings()
	_apply_mood("calm", true)
	if story == null:
		_show_error("No story loaded. Set 'story_path' on the TramaPlayer node.")
		return
	runner = TramaRunner.new(story)
	runner.scene_entered.connect(func(id, t): _enqueue("scene", [id, t]))
	runner.line_shown.connect(func(s, t, id): _enqueue("line", [s, t, id]))
	runner.choices_shown.connect(func(p, o): _enqueue("choices", [p, o]))
	runner.mood_changed.connect(func(m, ov): _enqueue("mood", [m, ov, runner.fade]))
	runner.stage_changed.connect(func(st): _enqueue("stage", [st]))
	runner.command.connect(func(n, a): _enqueue("cmd", [n, a]))
	runner.ended.connect(func(id, t, x): _enqueue("end", [id, t, x]))
	runner.failed.connect(func(m): _enqueue("error", [m]))

	if debug_start != "":
		_begin("" if debug_start == "<start>" else debug_start, debug_vars)
	elif resume_on_open and _has_save():
		_continue()
	elif show_title_screen:
		_show_title()
	else:
		_begin()


# --- frame loop & input -----------------------------------------------------------

func _process(delta: float) -> void:
	if _blocked == "wait":
		_wait_left -= delta
		if _wait_left <= 0.0:
			_blocked = ""
			_pump()
	if _typing:
		var before := int(_typed)
		_typed += delta * _cps()
		_body.visible_characters = int(_typed)
		if typing_blips and settings.get("blips", true) and sfx and _blip_note > 0 and int(_typed) != before:
			_blip_count += int(_typed) - before
			if _blip_count >= 3:
				_blip_count = 0
				sfx.blip(_blip_note, 0.35)
		if _body.visible_characters >= _body.get_total_character_count():
			_finish_typing()
	if _state == "line" and not _typing and _blocked == "":
		_next_hint.modulate.a = 0.4 + 0.4 * sin(Time.get_ticks_msec() * 0.005)
		var skipping := _skip or Input.is_key_pressed(KEY_CTRL)
		if skipping and (_cur_line_read or settings.get("skip_unread", false)) and _overlay_hidden():
			_skip_wait -= delta
			if _skip_wait <= 0.0:
				_skip_wait = 0.06
				_advance()
		elif _auto and _overlay_hidden():
			_auto_wait -= delta
			if _auto_wait <= 0.0 and not (settings.get("tts", false) and DisplayServer.tts_is_speaking()):
				_advance()
	if _state == "choice" and _choice_timeout > 0.0 and _overlay_hidden():
		_choice_timer -= delta
		_timer_bar.value = _choice_timer / _choice_timeout * 100.0
		if _choice_timer <= 0.0:
			_choice_timeout = 0.0
			_timer_bar.hide()
			_pick(_choice_default)


func _unhandled_input(event: InputEvent) -> void:
	if _state == "credits":
		var click: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
		if click or event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			_end_credits()
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if not _overlay_hidden():
			_close_overlay()
		elif _state in ["line", "choice", "chapter", "wait"]:
			_show_menu()
		return
	if not _overlay_hidden() or _state in ["title", "end", "", "starting"]:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_H:
				_show_history()
			KEY_A:
				_toggle_auto()
			KEY_BACKSPACE, KEY_PAGEUP:
				_do_rewind()
			KEY_F5:
				_save_slot(0)
				_toast(_t("Quick saved"))
			KEY_F9:
				_load_slot(0)
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_do_rewind()
			return
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN and _state == "line":
			_advance()
			return
	if _state != "line" and _blocked != "chapter":
		return
	var click: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	if click or event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		_stop_auto_skip_on_click()
		_advance()


func _advance() -> void:
	if _blocked == "chapter":
		_chapter.hide()
		_blocked = ""
		_pump()
		return
	if _blocked != "":
		return
	if _typing:
		_finish_typing()
		return
	if _state == "line":
		if settings.get("tts", false):
			DisplayServer.tts_stop()
		_sfx("page", 0.25)
		runner.advance()


func _stop_auto_skip_on_click() -> void:
	if _skip:
		_skip = false
		_skip_btn.button_pressed = false


# --- event queue --------------------------------------------------------------------

func _enqueue(kind: String, data: Array) -> void:
	_queue.append([kind, data])
	_pump()


func _pump() -> void:
	while not _queue.is_empty() and _blocked == "":
		var ev: Array = _queue.pop_front()
		var d: Array = ev[1]
		match ev[0]:
			"scene": _on_scene(d[0], d[1])
			"line": _on_line(d[0], d[1], d[2])
			"choices": _on_choices(d[0], d[1])
			"mood": _apply_mood(d[0], false, d[1], d[2])
			"stage": _apply_stage(d[0])
			"cmd": _on_command(d[0], d[1])
			"end": _on_end(d[0], d[1], d[2])
			"error": _show_error(d[0])


func _on_command(name: String, arg: String) -> void:
	match name:
		"wait":
			_wait_left = arg.to_float() if arg.is_valid_float() else 1.0
			_blocked = "wait"
			_state = "wait"
		"shake":
			_shake(arg.to_float() if arg.is_valid_float() else 12.0)
		"flash":
			_flash.color = Color(arg) if arg.begins_with("#") else Color.WHITE
			_flash.show()
			_flash.modulate.a = 0.8
			var tw := create_tween()
			tw.tween_property(_flash, "modulate:a", 0.0, 0.5)
			tw.tween_callback(_flash.hide)
		"fade":
			var parts := arg.split(" ", false)
			var to_black := parts.is_empty() or parts[0] != "in"
			var secs := parts[1].to_float() if parts.size() > 1 and parts[1].is_valid_float() else 1.0
			_fade.show()
			_blocked = "fade"
			var tw := create_tween()
			tw.tween_property(_fade, "modulate:a", 1.0 if to_black else 0.0, secs)
			tw.tween_callback(func():
				if not to_black:
					_fade.hide()
				_blocked = ""
				_pump())
		"chapter":
			_chapter.text = arg
			_chapter.show()
			_chapter.modulate.a = 0.0
			create_tween().tween_property(_chapter, "modulate:a", 1.0, 0.8)
			_blocked = "chapter"
			_state = "chapter"
			_box.hide()
			_sfx("choice_show", 0.6)
		"sfx":
			var a := arg.split(" ", false)
			if not a.is_empty() and audio and not _skip:
				audio.play_sfx(a[0], a[1].to_float() if a.size() > 1 and a[1].is_valid_float() else 1.0,
					a[2].to_float() if a.size() > 2 and a[2].is_valid_float() else 1.0)
		"clear":
			_body.text = ""
			_speaker.text = ""
		_:
			push_warning("Trama: unknown command @%s" % name)


# --- flow ---------------------------------------------------------------------------

## Leaves the story (autosaving a game in progress) and asks the host to
## close it.
func _exit() -> void:
	if runner and _state in ["line", "choice"]:
		_autosave()
	_close_overlay()
	audio.stop_all()
	exit_requested.emit()


func _show_title() -> void:
	_state = "title"
	_stage_layer.hide()
	_close_overlay()
	_credits_layer.hide()
	_title_layer.show()
	_game_layer.hide()
	_end_layer.hide()
	var tk := story.key_for(story.get_start_id() + ".title")
	var tt := TranslationServer.translate(tk)
	_title_label.text = story.get_title() if tt == tk or TranslationServer.get_locale().left(2) == story.locale.left(2) else String(tt)
	var found := _load_endings().size()
	var total := _all_endings().size()
	_endings_label.text = _t("Endings discovered: %d / %d") % [found, total] if total > 0 else ""
	_continue_btn.visible = _has_save()
	_credits_title_btn.visible = _credits_text() != ""
	(_continue_btn if _continue_btn.visible else _title_layer.find_child("NewGame", true, false)).grab_focus()
	# the title screen's atmosphere is the Start node's (calm if it has none)
	var st: Dictionary = story.nodes.get(story.get_start_id(), {})
	var m := str(st.get("mood", ""))
	_apply_mood(m if TramaMoods.names().has(m) else "calm", false, st.get("mood_override", {}), float(st.get("transition", -1.0)))


func _begin(from_id := "", overrides := {}) -> void:
	_enter_game()
	runner.start(from_id, TramaScript.normalize(overrides))


func _enter_game() -> void:
	_state = "starting"
	_stage_layer.show()
	_title_layer.hide()
	_end_layer.hide()
	_game_layer.show()
	_close_overlay()
	_credits_layer.hide()
	_queue.clear()
	_blocked = ""
	_rewind.clear()
	_log.clear()
	_fade.hide()
	_chapter.hide()
	_fade.modulate.a = 0.0


func _continue() -> void:
	var state = TramaSaves.autosave(story_path)
	_enter_game()
	if state is Dictionary:
		runner.load_state(state)
	else:
		runner.start()


func _autosave() -> void:
	TramaSaves.set_autosave(story_path, runner.get_state())


func _has_save() -> bool:
	return TramaSaves.has_save(story_path)


func _clear_autosave() -> void:
	TramaSaves.clear_autosave(story_path)


## The story with the most recent game in progress ("" if none).
static func last_played() -> String:
	return TramaSaves.last_played()


## True if the story at this path has a game in progress (for menus).
static func has_save(path: String) -> bool:
	return TramaSaves.has_save(path)


## Ids of the endings the player has reached in the story at this path.
static func endings_found(path: String) -> Array:
	return TramaSaves.endings_found(path)


# --- runner events ------------------------------------------------------------------

func _on_scene(_id: String, title: String) -> void:
	if title == "" or _rewinding:
		return
	_scene_label.text = title
	var tw := create_tween()
	_scene_label.modulate.a = 0.0
	tw.tween_property(_scene_label, "modulate:a", 1.0, 0.6)
	tw.tween_interval(2.0)
	tw.tween_property(_scene_label, "modulate:a", 0.0, 1.0)


func _on_line(speaker: String, text: String, line_id: String) -> void:
	_state = "line"
	_rewinding = false
	_clear_choices()
	_box.show()
	var ch := _character(speaker)
	_highlight_speaker(str(ch.get("id", "")) if not ch.is_empty() else "")
	var shown_name: String = ch.get("name", speaker) if not ch.is_empty() else speaker
	_speaker.visible = shown_name != ""
	_speaker.text = shown_name
	var color: Color = Color(ch["color"]) if ch.has("color") and ch["color"] != "" else _speaker_color(speaker)
	_speaker.add_theme_color_override("font_color", color)
	_blip_note = int(ch.get("blip", 0)) if not ch.is_empty() else (64 if speaker != "" else 0)
	_body.text = text
	_typed = 0.0
	_body.visible_characters = 0
	_typing = _cps() > 0.0
	if not _typing:
		_finish_typing()
	_next_hint.modulate.a = 0.0
	var key := runner.line_key(line_id)
	_cur_line_read = _read.has(key)
	_read[key] = true
	_log.append({"speaker": shown_name, "text": text, "color": color.to_html(false)})
	_push_rewind()
	if settings.get("tts", false):
		_speak((shown_name + ". " if shown_name != "" else "") + _strip_bbcode(text))
	_autosave()


func _on_choices(prompt: String, options: Array) -> void:
	_state = "choice"
	_rewinding = false
	_typing = false
	_skip = false
	if _skip_btn:
		_skip_btn.button_pressed = false
	_next_hint.modulate.a = 0.0
	if prompt != "":
		_box.show()
		_speaker.hide()
		_body.text = "[i]%s[/i]" % prompt
		_body.visible_characters = -1
		if settings.get("tts", false):
			_speak(_strip_bbcode(prompt))
	_clear_choices()
	for o in options:
		var b := Button.new()
		b.text = o["text"]
		b.custom_minimum_size = Vector2(_ui["choice_w"], 42 if _ui["compact"] or options.size() > 4 else 52)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.pressed.connect(_pick.bind(o["index"]))
		_choices.add_child(b)
	(_choices.get_child(0) as Button).grab_focus()
	_fit_choices.call_deferred()
	var d := runner.current_node()
	_choice_timeout = float(d.get("timeout", 0.0))
	if _choice_timeout > 0.0:
		_choice_timer = _choice_timeout
		var want := int(d.get("timeout_option", 0))
		_choice_default = options[0]["index"]
		for o in options:
			if o["index"] == want:
				_choice_default = want
		_timer_bar.show()
		_timer_bar.value = 100
	else:
		_timer_bar.hide()
	_log.append({"speaker": "", "text": "[i]%s[/i]" % prompt if prompt != "" else "", "color": "ffffff"})
	_push_rewind()
	_sfx("choice_show")
	_autosave()


func _pick(index: int) -> void:
	if _state != "choice":
		return
	_choice_timeout = 0.0
	_timer_bar.hide()
	var d := runner.current_node()
	if index < d.get("options", []).size():
		var text := TramaScript.interpolate(str(d["options"][index].get("text", "")), runner.vars)
		_log.append({"speaker": "", "text": "[color=#ffb060]▸ %s[/color]" % text, "color": "ffffff"})
	_sfx("choice_pick")
	_clear_choices()
	runner.choose(index)


func _on_end(id: String, title: String, text: String) -> void:
	_state = "end"
	_auto = false
	_stage_layer.hide()
	_clear_choices()
	_sfx("ending")
	_record_ending(runner.cur.path + ":" + id if id != "" else "")
	TramaSaves.save_read_lines(_read)
	_clear_autosave()
	_game_layer.hide()
	_end_layer.show()
	_end_layer.modulate.a = 0.0
	create_tween().tween_property(_end_layer, "modulate:a", 1.0, 1.2)
	var found := _load_endings().size()
	_end_kicker.text = _t("ENDING  ·  %d / %d discovered") % [found, _all_endings().size()] if id != "" else _t("THE END")
	_end_title.text = _t(title) if title == "The End" else title
	_end_text.text = text
	var node: Dictionary = runner.cur.nodes.get(id, {}) if runner.cur else {}
	_credits_end_btn.visible = _credits_text() != "" and bool(node.get("credits", true))
	(_credits_end_btn if _credits_end_btn.visible else _end_layer.find_child("BackBtn", true, false)).grab_focus()


# --- credits ----------------------------------------------------------------------------

## The story's credits (the main file's; a chapter file's if the main has none).
func _credits_text() -> String:
	if story and story.credits.strip_edges() != "":
		return story.credits
	if runner and runner.cur and runner.cur.credits.strip_edges() != "":
		return runner.cur.credits
	return ""


## Rolls the credits over the current atmosphere (the ending's, or the title
## screen's). from: "end" or "title" (where to go back afterwards).
func _roll_credits(from: String) -> void:
	var text := _credits_text()
	if text == "":
		return
	_credits_from = from
	_state = "credits"
	_close_overlay()
	_title_layer.hide()
	_end_layer.hide()
	for c in _credits_box.get_children():
		c.queue_free()
	var width := minf(720.0, _ui["w"] - 2.0 * _ui["margin"])
	_credits_box.custom_minimum_size.x = width
	for raw in text.split("\n"):
		_credits_box.add_child(_credit_line(raw.strip_edges(), width))
	_credits_box.add_child(_spacer(40))
	_credits_layer.show()
	_credits_layer.modulate.a = 0.0
	_credits_box.position = Vector2((_ui["w"] - width) / 2.0, _ui["h"])
	await get_tree().process_frame
	await get_tree().process_frame
	if _state != "credits":
		return
	var h := _credits_box.get_combined_minimum_size().y
	_credits_box.size.y = h
	var secs: float = (h + float(_ui["h"])) / 42.0  # about 42 px per second
	create_tween().tween_property(_credits_layer, "modulate:a", 1.0, 0.6)
	_credits_tween = create_tween()
	_credits_tween.tween_property(_credits_box, "position:y", -h, secs)
	_credits_tween.finished.connect(_end_credits)


## One credits line: "# Big title", "## Section", "Role: Name", text, or
## an empty line (space).
func _credit_line(line: String, width: float) -> Control:
	if line == "":
		return _spacer(28)
	if line.begins_with("## "):
		var h2 := _label(line.substr(3).to_upper(), 16, HORIZONTAL_ALIGNMENT_CENTER)
		h2.modulate.a = 0.6
		var v := VBoxContainer.new()
		v.mouse_filter = MOUSE_FILTER_IGNORE
		v.add_child(_spacer(18))
		v.add_child(h2)
		return v
	if line.begins_with("# "):
		var h1 := _label(line.substr(2), 44, HORIZONTAL_ALIGNMENT_CENTER)
		h1.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		h1.custom_minimum_size.x = width
		return h1
	var colon := line.find(": ")
	if colon > 0 and colon < 40:
		var row := HBoxContainer.new()
		row.mouse_filter = MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 24)
		var role := _label(line.substr(0, colon), 20, HORIZONTAL_ALIGNMENT_RIGHT)
		role.modulate.a = 0.6
		role.size_flags_horizontal = SIZE_EXPAND_FILL
		role.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var who := _label(line.substr(colon + 2), 20, HORIZONTAL_ALIGNMENT_LEFT)
		who.size_flags_horizontal = SIZE_EXPAND_FILL
		who.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(role)
		row.add_child(who)
		return row
	var l := _label(line, 22, HORIZONTAL_ALIGNMENT_CENTER)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = width
	return l


func _end_credits() -> void:
	if _state != "credits":
		return
	if _credits_tween and _credits_tween.is_valid():
		_credits_tween.kill()
	_credits_layer.hide()
	if _credits_from == "end":
		_state = "end"
		_end_layer.show()
		_end_layer.find_child("BackBtn", true, false).grab_focus()
	else:
		_show_title()


func _show_error(msg: String) -> void:
	push_error("Trama: " + msg)
	_title_layer.hide()
	_end_layer.hide()
	_game_layer.show()
	_box.show()
	_speaker.text = _t("Error")
	_speaker.show()
	_body.text = "[color=#ff8080]%s[/color]" % msg
	_body.visible_characters = -1
	_state = "error"


# --- rewind / history -----------------------------------------------------------------

func _push_rewind() -> void:
	_rewind.append({"state": runner.get_state(), "log": _log.size()})
	if _rewind.size() > MAX_REWIND:
		_rewind.pop_front()


func _do_rewind() -> void:
	if _rewind.size() < 2 or _blocked != "":
		return
	_rewind.pop_back()
	var prev: Dictionary = _rewind.pop_back()
	_log.resize(max(0, int(prev["log"]) - 1))
	_queue.clear()
	_typing = false
	_choice_timeout = 0.0
	_timer_bar.hide()
	_rewinding = true
	runner.load_state(prev["state"])


func _show_history() -> void:
	var panel := _open_overlay("History")
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.scroll_following = true
	rt.custom_minimum_size = Vector2(minf(760.0, _overlay_width()), minf(440.0, _ui["h"] * 0.55))
	rt.add_theme_font_size_override("normal_font_size", int(_text_size() * 0.8))
	rt.add_theme_font_size_override("italics_font_size", int(_text_size() * 0.8))
	for e in _log:
		if e["text"] == "":
			continue
		if e["speaker"] != "":
			rt.append_text("[color=#%s][b]%s[/b][/color]\n" % [e["color"], e["speaker"]])
		rt.append_text(e["text"] + "\n\n")
	if _log.is_empty():
		rt.append_text("[i]%s[/i]" % _t("Nothing yet."))
	panel.add_child(rt)
	panel.add_child(_menu_button("Close", _close_overlay))


# --- menus / overlays ---------------------------------------------------------------------

func _overlay_hidden() -> bool:
	return not _overlay.visible


func _open_overlay(title: String) -> VBoxContainer:
	for c in _overlay.get_children():
		if c.name != "Dim":
			c.queue_free()
	_overlay.show()
	var cc := CenterContainer.new()
	cc.set_anchors_preset(PRESET_FULL_RECT)
	_overlay.add_child(cc)
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.06, 0.08, 0.92)
	sb.set_corner_radius_all(14)
	sb.set_content_margin_all(18 if _ui["compact"] else 28)
	pc.add_theme_stylebox_override("panel", sb)
	cc.add_child(pc)
	_overlay_scroll = ScrollContainer.new()
	_overlay_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pc.add_child(_overlay_scroll)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10 if _ui["compact"] else 12)
	v.size_flags_horizontal = SIZE_EXPAND_FILL
	_overlay_scroll.add_child(v)
	_overlay_box = v
	var t := _label(_t(title), 26 if _ui["compact"] else 30, HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(t)
	_fit_overlay.call_deferred()
	return v


func _close_overlay() -> void:
	_overlay.hide()
	for c in _overlay.get_children():
		if c.name != "Dim":
			c.queue_free()
	if _state == "choice" and _choices.get_child_count() > 0:
		(_choices.get_child(0) as Button).grab_focus.call_deferred()


func _show_menu() -> void:
	var v := _open_overlay("Paused")
	var first := _menu_button("Resume", _close_overlay)
	v.add_child(first)
	v.add_child(_menu_button("Save", _show_slots.bind(true)))
	v.add_child(_menu_button("Load", _show_slots.bind(false)))
	v.add_child(_menu_button("History", _show_history))
	v.add_child(_menu_button("Settings", _show_settings))
	v.add_child(_menu_button("Title screen", _show_title))
	if exit_button:
		v.add_child(_menu_button("Back to library", _exit))
	elif not OS.has_feature("web"):  # browsers can't be closed by the game
		v.add_child(_menu_button("Quit", get_tree().quit))
	first.grab_focus.call_deferred()


func _show_slots(saving: bool) -> void:
	var v := _open_overlay(_t("Save game") if saving else _t("Load game"))
	var grid := GridContainer.new()
	grid.columns = 2 if _ui["w"] >= 820.0 else 1
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	v.add_child(grid)
	var slot_w := minf(360.0, (_overlay_width() - 12.0 * (grid.columns - 1)) / grid.columns)
	var slots := _slots()
	var first: Button
	for i in range(1, SLOT_COUNT + 1):
		var s = slots.get(str(i))
		var b := Button.new()
		b.custom_minimum_size = Vector2(slot_w, 68 if _ui["compact"] else 76)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.text = (_t("Slot %d") % i) + "\n" + (("%s  ·  %s" % [s["date"], s["label"]]) if s else _t("(empty)"))
		b.disabled = not saving and s == null
		b.pressed.connect(func():
			if saving:
				_save_slot(i)
				_show_slots(true)
				_toast(_t("Saved to slot %d") % i)
			else:
				_load_slot(i))
		grid.add_child(b)
		if first == null and not b.disabled:
			first = b
	var q = slots.get("0")
	if not saving and q:
		var qb := _menu_button(_t("Quick save  ·  %s") % q["date"], _load_slot.bind(0))
		v.add_child(qb)
	v.add_child(_menu_button("Back", _show_menu if _state in ["line", "choice"] else _close_overlay))
	if first:
		first.grab_focus.call_deferred()


func _slots() -> Dictionary:
	return TramaSaves.slots(story_path)


func _save_slot(i: int) -> void:
	if runner == null or _state not in ["line", "choice"]:
		return
	var label := _speaker.text + ": " if _speaker.visible and _speaker.text != "" else ""
	label += _strip_bbcode(_body.text).left(40)
	TramaSaves.save_slot(story_path, i, runner.get_state(), label)


func _load_slot(i: int) -> void:
	var s = _slots().get(str(i))
	if s == null:
		return
	_enter_game()
	runner.load_state(s["state"])


func _show_settings() -> void:
	var v := _open_overlay("Settings")
	var grid := GridContainer.new()
	grid.columns = 2 if _ui["w"] >= 700.0 else 1
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 4 if grid.columns == 1 else 6)
	v.add_child(grid)
	_setting_slider(grid, "Text speed", "text_speed", 0.0, 2.0)
	_setting_slider(grid, "Text size", "text_scale", 0.75, 1.5)
	_setting_slider(grid, "Auto speed", "auto_speed", 0.5, 2.0)
	_setting_slider(grid, "Music volume", "music", 0.0, 1.0)
	_setting_slider(grid, "Ambience volume", "ambience", 0.0, 1.0)
	_setting_slider(grid, "Effects volume", "sfx", 0.0, 1.0)
	_setting_check(grid, "Typing sounds", "blips")
	_setting_check(grid, "Skip unread text too", "skip_unread")
	_setting_check(grid, "Solid text box (high contrast)", "solid_box")
	var tts_ok := not DisplayServer.tts_get_voices().is_empty()
	_setting_check(grid, _t("Read text aloud") + ("" if tts_ok else _t(" (no voices found)")), "tts")
	_setting_check(grid, "Fullscreen", "fullscreen")
	var locales := TranslationServer.get_loaded_locales()
	if locales.size() > 0:
		var l := _label(_t("Language"), 20)
		grid.add_child(l)
		var ob := OptionButton.new()
		var all := ["(default)"] + Array(locales)
		for loc in all:
			ob.add_item(_t(loc) if loc == "(default)" else TranslationServer.get_locale_name(loc))
		ob.select(max(0, all.find(settings.get("locale", "(default)"))))
		ob.item_selected.connect(func(i):
			settings["locale"] = all[i]
			_apply_settings()
			_save_settings())
		grid.add_child(ob)
	v.add_child(_menu_button("Back", _show_menu if _state in ["line", "choice"] else _close_overlay))


func _setting_slider(grid: GridContainer, label: String, key: String, lo: float, hi: float) -> void:
	grid.add_child(_label(_t(label), 18 if _ui["compact"] else 20))
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 0.05
	s.value = settings.get(key, 1.0)
	s.custom_minimum_size = Vector2(minf(260.0, _overlay_width() * (0.45 if grid.columns == 2 else 1.0)), 32)
	s.value_changed.connect(func(x):
		settings[key] = x
		_apply_settings()
		_save_settings())
	grid.add_child(s)


func _setting_check(grid: GridContainer, label: String, key: String) -> void:
	grid.add_child(_label(_t(label), 18 if _ui["compact"] else 20))
	var c := CheckButton.new()
	c.button_pressed = settings.get(key, false)
	c.toggled.connect(func(on):
		settings[key] = on
		_apply_settings()
		_save_settings())
	grid.add_child(c)


# --- settings -----------------------------------------------------------------------------

func _load_settings() -> void:
	settings = TramaSaves.load_settings({"text_speed": 1.0, "text_scale": 1.0, "auto_speed": 1.0, "music": music_volume,
		"ambience": ambience_volume, "sfx": sfx_volume, "blips": typing_blips, "skip_unread": false,
		"solid_box": false, "tts": false, "fullscreen": false, "locale": "(default)"})


func _save_settings() -> void:
	TramaSaves.save_settings(settings)


func _apply_settings() -> void:
	TramaAudioDirector.set_volumes(settings["music"], settings["ambience"], settings["sfx"])
	var ts := _text_size()
	if _body:
		for k in ["normal_font_size", "italics_font_size", "bold_font_size", "bold_italics_font_size"]:
			_body.add_theme_font_size_override(k, ts)
		_speaker.add_theme_font_size_override("font_size", ts - 2)
		_box_style.bg_color = Color(0.02, 0.02, 0.03, 0.96) if settings.get("solid_box", false) else box_color
	var want_fs: bool = settings.get("fullscreen", false)
	var is_fs := DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
	if want_fs != is_fs:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if want_fs else DisplayServer.WINDOW_MODE_WINDOWED)
	var loc: String = settings.get("locale", "(default)")
	TranslationServer.set_locale(loc if loc != "(default)" else OS.get_locale())


func _cps() -> float:
	var sp: float = settings.get("text_speed", 1.0)
	return 0.0 if sp >= 1.99 else chars_per_second * sp * sp


func _text_size() -> int:
	return int(text_size * float(settings.get("text_scale", 1.0)))


# --- audio & effects ----------------------------------------------------------------------

func _setup_audio() -> void:
	audio = TramaAudioDirector.new()
	audio.music_enabled = music_enabled
	audio.ambience_enabled = ambience_enabled
	add_child(audio)
	if sfx_enabled:
		sfx = audio.sfx
	if story:
		_prewarm_sounds.call_deferred()


## Renders the sounds the story uses ahead of time, so they play instantly.
func _prewarm_sounds() -> void:
	var re := RegEx.create_from_string("^@sfx\\s+(\\S+)")
	var names := ["choice_show", "choice_pick", "page", "ending"]
	for d in story.nodes.values():
		for l in d.get("lines", []):
			var m := re.search(str(l["text"]).strip_edges())
			if m and not names.has(m.get_string(1)):
				names.append(m.get_string(1))
	TramaSoundLibrary.prewarm_async(names)  # built-in sounds: on a worker thread
	for n in names:
		if sfx and not TramaSoundLibrary.has(n):
			sfx.get_stream(n)  # project files: load now (fast)


func _sfx(name: String, volume := 1.0) -> void:
	if sfx and not (_skip and name == "page"):
		sfx.play(name, volume)


func _apply_mood(m: String, instant := false, overrides := {}, fade := -1.0) -> void:
	var p := TramaMoods.get_preset(m, overrides)
	_bg.apply(p["bg"], instant, fade)
	if audio:
		audio.apply(p, fade, instant)


func _shake(strength: float) -> void:
	var tw := create_tween()
	for i in 8:
		var off := Vector2(randf_range(-1, 1), randf_range(-1, 1)) * strength * (1.0 - i / 8.0)
		tw.tween_property(_game_layer, "position", off, 0.04)
	tw.tween_property(_game_layer, "position", Vector2.ZERO, 0.04)


func _speak(text: String) -> void:
	var voices := DisplayServer.tts_get_voices_for_language(TranslationServer.get_locale().left(2))
	if voices.is_empty():
		voices = DisplayServer.tts_get_voices_for_language("en")
	if voices.is_empty():
		return
	DisplayServer.tts_stop()
	DisplayServer.tts_speak(text, voices[0])


func _toggle_auto() -> void:
	_auto = not _auto
	_auto_btn.button_pressed = _auto
	_auto_wait = 0.5


func _toast(text: String) -> void:
	_scene_label.text = text
	_scene_label.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(1.2)
	tw.tween_property(_scene_label, "modulate:a", 0.0, 0.6)


# --- endings ------------------------------------------------------------------------------

func _load_endings() -> Array:
	return endings_found(story_path)


## All endings across the story and every file it jumps to / calls.
func _all_endings() -> Array:
	var out := []
	var seen := {}
	var queue := [story.path]
	while not queue.is_empty():
		var p: String = queue.pop_back()
		if seen.has(p):
			continue
		seen[p] = true
		var s := story if p == story.path else TramaStory.load_file(p)
		if s == null:
			continue
		for e in s.get_endings():
			out.append(p + ":" + e)
		for d in s.nodes.values():
			if d["type"] in ["jump", "call"] and str(d.get("story", "")) != "":
				queue.append(d["story"])
	return out


func _record_ending(id: String) -> void:
	TramaSaves.record_ending(story_path, id)


# --- responsive layout ------------------------------------------------------------------

func _is_mobile() -> bool:
	match device_class:
		1: return false
		2: return true
	return OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")


## Picks the base resolution: 720 px on the short side on desktop, 520 on
## phones (so text is bigger), matching the current orientation; "expand"
## lets the extra space go to the longer side instead of black bars.
func _configure_window() -> void:
	if not responsive or not is_inside_tree():
		return
	var win := get_window()
	var phys := Vector2(win.size)
	if phys.x <= 0 or phys.y <= 0:
		return
	var short := 520.0 if _is_mobile() else 720.0
	var long := short * 16.0 / 9.0
	var want := Vector2i(int(short), int(long)) if phys.y > phys.x else Vector2i(int(long), int(short))
	win.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	if win.content_scale_size != want:
		win.content_scale_size = want
	if _is_mobile() and OS.has_feature("mobile"):
		DisplayServer.screen_set_orientation(DisplayServer.SCREEN_SENSOR)


func _on_viewport_resized() -> void:
	_configure_window()
	_apply_layout.call_deferred()


## Screen-edge insets (notches, rounded corners, home bar) in canvas units.
func _safe_insets() -> Vector4:
	if not OS.has_feature("mobile"):
		return Vector4.ZERO
	var win := get_window()
	var safe := DisplayServer.get_display_safe_area()
	var full := Rect2i(win.position, win.size)
	if safe.size.x <= 0 or full.size.x <= 0:
		return Vector4.ZERO
	var k := size.x / float(full.size.x)
	return Vector4(maxf(0, safe.position.x - full.position.x) * k, maxf(0, safe.position.y - full.position.y) * k,
		maxf(0, full.end.x - safe.end.x) * k, maxf(0, full.end.y - safe.end.y) * k)


## Re-lays out every screen for the current size. Runs on every resize.
## The numbers come from TramaLayout (shared with the editor's previews).
func _apply_layout() -> void:
	if _box == null or size.x < 2.0 or size.y < 2.0:
		return
	var L := TramaLayout.compute(size.x, size.y, _safe_insets(), _choices.get_child_count())
	var compact: bool = L["compact"]
	_ui = {"w": L["w"], "h": L["h"], "compact": compact, "portrait": L["portrait"], "margin": L["margin"],
		"ins": L["ins"], "button_w": L["button_w"], "choice_w": L["choice_w"]}

	# text box + quick menu
	_box.offset_left = L["box_left"]
	_box.offset_right = -L["box_right"]
	_box_style.set_content_margin_all(L["box_pad"])
	_box_style.content_margin_left = L["box_pad_x"]
	_box_style.content_margin_right = L["box_pad_x"]
	_quick_menu.offset_bottom = -L["quick_bottom"]
	_quick_menu.offset_top = -(L["quick_bottom"] + L["quick_h"])
	_quick_menu.offset_right = -L["quick_right"]
	if L["quick_full"]:
		_quick_menu.anchor_left = 0.0
		_quick_menu.offset_left = L["quick_left"]
		_quick_menu.alignment = BoxContainer.ALIGNMENT_CENTER
	else:
		_quick_menu.anchor_left = 1.0
		_quick_menu.offset_left = -(L["quick_right"] + L["quick_width"])
		_quick_menu.alignment = BoxContainer.ALIGNMENT_END
	_box.offset_bottom = -L["box_bottom"]
	for b in _quick_menu.get_children():
		b.size_flags_horizontal = SIZE_EXPAND_FILL if compact else SIZE_FILL
		b.add_theme_font_size_override("font_size", L["quick_font"])
	_box.offset_top = -L["box_top"]

	# choices: centred in the space above the box, scrolling if they don't fit
	_choices_center.offset_top = L["choices_top"]
	_choices_center.offset_bottom = -L["choices_bottom"]
	_choices_center.offset_left = L["choices_left"]
	_choices_center.offset_right = -L["choices_right"]
	_choices.add_theme_constant_override("separation", int(L["choice_gap"]))
	for b in _choices.get_children():
		b.custom_minimum_size = Vector2(L["choice_w"], L["choice_h"])
	_timer_bar.custom_minimum_size.x = L["choice_w"]
	_fit_choices()

	_scene_label.position = L["scene_label_pos"]
	_scene_label.add_theme_font_size_override("font_size", L["scene_label_font"])

	# title, chapter card and ending screens
	_title_label.add_theme_font_size_override("font_size", L["title_font"])
	_title_label.custom_minimum_size.x = L["title_w"]
	_chapter.add_theme_font_size_override("font_size", L["chapter_font"])
	_chapter.offset_left = L["choices_left"]
	_chapter.offset_right = -L["choices_right"]
	_end_title.add_theme_font_size_override("font_size", L["end_title_font"])
	_end_title.custom_minimum_size.x = L["end_title_w"]
	_end_text.custom_minimum_size.x = L["end_text_w"]
	_end_text.add_theme_font_size_override("font_size", L["end_text_font"])
	for layer in [_title_layer, _end_layer]:
		for b in layer.find_children("*", "Button", true, false):
			b.custom_minimum_size = Vector2(L["button_w"], L["button_h"])
			b.size_flags_horizontal = SIZE_SHRINK_CENTER
	if _overlay.visible:
		_fit_overlay()
	_layout_stage(false)


# --- portraits -------------------------------------------------------------------------

const STAGE_X := {"left": 0.22, "center": 0.5, "right": 0.78}
## Portrait height, as a share of the screen height.
const PORTRAIT_H := 0.8
const DIM := Color(0.62, 0.62, 0.68)


## Shows the runner's stage: new portraits fade in, gone ones fade out,
## moved ones glide, a new expression swaps the picture.
func _apply_stage(stage: Dictionary) -> void:
	_stage = stage
	for id in _portraits.keys():
		if not stage.has(id):
			var gone: TextureRect = _portraits[id]
			_portraits.erase(id)
			var tw := create_tween()
			tw.tween_property(gone, "modulate:a", 0.0, 0.35)
			tw.tween_callback(gone.queue_free)
	for id in stage:
		var ch := story.get_character(id) if story else {}
		var path := str(ch.get("portraits", {}).get(stage[id].get("expr", "default"), ""))
		var tex := TramaMoods.load_image(path)
		var t: TextureRect = _portraits.get(id)
		if t == null:
			t = TextureRect.new()
			t.mouse_filter = MOUSE_FILTER_IGNORE
			t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			t.modulate.a = 0.0
			_stage_layer.add_child(t)
			_portraits[id] = t
			t.texture = tex
			_place_portrait(t, stage[id], false)
			create_tween().tween_property(t, "modulate:a", 1.0, 0.35)
		else:
			t.texture = tex
	_layout_stage(true)


func _layout_stage(animate: bool) -> void:
	if _stage_layer == null:
		return
	for id in _portraits:
		if _stage.has(id):
			_place_portrait(_portraits[id], _stage[id], animate)


func _place_portrait(t: TextureRect, spot: Dictionary, animate: bool) -> void:
	var w: float = _ui["w"]
	var h: float = _ui["h"]
	var ph := h * PORTRAIT_H
	var aspect := 0.6
	if t.texture and t.texture.get_height() > 0:
		aspect = float(t.texture.get_width()) / t.texture.get_height()
	var pw := minf(ph * aspect, w * 0.45)
	var x: float = w * float(STAGE_X.get(spot.get("at", "center"), 0.5)) - pw * 0.5
	var rect := Rect2(Vector2(x, h - ph), Vector2(pw, ph))
	if animate and t.size.x > 0.0:
		var tw := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
		tw.tween_property(t, "position", rect.position, 0.4)
		tw.tween_property(t, "size", rect.size, 0.4)
	else:
		t.position = rect.position
		t.size = rect.size


## The character speaking stays bright, the others step back a little.
func _highlight_speaker(id: String) -> void:
	for pid in _portraits:
		var t: TextureRect = _portraits[pid]
		var target := Color(1, 1, 1, t.modulate.a) if id == "" or pid == id else Color(DIM.r, DIM.g, DIM.b, t.modulate.a)
		t.self_modulate = Color(target.r, target.g, target.b, 1.0)


func _overlay_width() -> float:
	var pad := 36.0 if _ui["compact"] else 56.0
	return _ui["w"] - 2.0 * _ui["margin"] - _ui["ins"].x - _ui["ins"].z - pad


## Caps the open menu to the screen; anything taller scrolls.
func _fit_overlay() -> void:
	if _overlay_scroll == null or not is_instance_valid(_overlay_scroll):
		return
	var content := _overlay_box.get_combined_minimum_size()
	var pad := 36.0 if _ui["compact"] else 56.0
	var avail := Vector2(_overlay_width(), _ui["h"] - 2.0 * _ui["margin"] - _ui["ins"].y - _ui["ins"].w - pad)
	_overlay_scroll.custom_minimum_size = Vector2(minf(content.x, avail.x), minf(content.y, avail.y))


func _fit_choices() -> void:
	if _choices_scroll == null:
		return
	var content := _choices.get_combined_minimum_size()
	var avail: float = _ui["h"] + _box.offset_top - 12.0 - (_ui["ins"].y + _ui["margin"]) - 16.0
	if _timer_bar.visible:
		avail -= 12.0
	var bar := _choices_scroll.get_v_scroll_bar()
	var extra := bar.size.x + 6.0 if content.y > avail else 0.0  # room for the scrollbar
	_choices.add_theme_constant_override("separation", 8 if _ui["compact"] or _choices.get_child_count() > 4 else 12)
	_choices_scroll.custom_minimum_size = Vector2(_ui["choice_w"] + extra, clampf(content.y, 0.0, maxf(avail, 60.0)))


## Interface string in the player's language.
func _t(text: String) -> String:
	if ui_strings.has(text):
		return ui_strings[text]
	var loc: String = settings.get("locale", "(default)")
	if loc == "(default)":
		loc = story.locale if story else "en"
	return UI.get(loc.left(2), {}).get(text, text)


# --- helpers ------------------------------------------------------------------------------

func _finish_typing() -> void:
	_typing = false
	_body.visible_characters = -1
	var words := _strip_bbcode(_body.text).split(" ", false).size()
	_auto_wait = (1.0 + words * 0.25) / float(settings.get("auto_speed", 1.0))


func _clear_choices() -> void:
	for c in _choices.get_children():
		c.queue_free()


func _character(speaker: String) -> Dictionary:
	if speaker == "" or story == null:
		return {}
	for ch in (runner.cur.characters if runner else story.characters):
		if ch.get("id", "") == speaker or ch.get("name", "") == speaker:
			return ch
	return {}


func _speaker_color(speaker: String) -> Color:
	if speaker == "":
		return Color.WHITE
	var h := float(abs(speaker.hash()) % 360) / 360.0
	return Color.from_hsv(h, 0.35, 1.0)


static func _strip_bbcode(t: String) -> String:
	var re := RegEx.create_from_string("\\[[^\\]]*\\]")
	return re.sub(t, "", true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE:
		if not _read.is_empty():
			TramaSaves.save_read_lines(_read)
		TramaSoundLibrary.finish()


# --- UI construction ----------------------------------------------------------------------

func _build_ui() -> void:
	theme = custom_theme if custom_theme else _make_theme()

	_bg = TramaBackground.new()
	_full(_bg)
	add_child(_bg)
	_apply_background_quality()

	# Title screen
	_title_layer = _center_layer()
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 14)
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	_title_layer.add_child(tv)
	_title_label = _label("", 60, HORIZONTAL_ALIGNMENT_CENTER)
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tv.add_child(_title_label)
	_endings_label = _label("", 18, HORIZONTAL_ALIGNMENT_CENTER)
	_endings_label.modulate.a = 0.7
	tv.add_child(_endings_label)
	tv.add_child(_spacer(30))
	_continue_btn = _menu_button("Continue", _continue)
	tv.add_child(_continue_btn)
	var ng := _menu_button("New Game", _begin)
	ng.name = "NewGame"
	tv.add_child(ng)
	tv.add_child(_menu_button("Load", _show_slots.bind(false)))
	tv.add_child(_menu_button("Settings", _show_settings))
	_credits_title_btn = _menu_button("Credits", _roll_credits.bind("title"))
	tv.add_child(_credits_title_btn)
	if exit_button:
		tv.add_child(_menu_button("Library", _exit))
	elif not OS.has_feature("web"):  # browsers can't be closed by the game
		tv.add_child(_menu_button("Quit", get_tree().quit))

	# Portraits, behind the text box
	_stage_layer = Control.new()
	_full(_stage_layer)
	_stage_layer.hide()
	add_child(_stage_layer)

	# Game layer
	_game_layer = Control.new()
	_full(_game_layer)
	add_child(_game_layer)
	_scene_label = _label("", 20)
	_scene_label.position = Vector2(48, 36)
	_scene_label.modulate.a = 0.0
	_game_layer.add_child(_scene_label)

	var cc := CenterContainer.new()
	cc.set_anchors_preset(PRESET_FULL_RECT)
	cc.offset_bottom = -220
	cc.mouse_filter = MOUSE_FILTER_IGNORE
	_game_layer.add_child(cc)
	_choices_center = cc
	var cv := VBoxContainer.new()
	cv.mouse_filter = MOUSE_FILTER_IGNORE
	cc.add_child(cv)
	_choices_scroll = ScrollContainer.new()
	_choices_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_choices_scroll.mouse_filter = MOUSE_FILTER_PASS
	cv.add_child(_choices_scroll)
	_choices = VBoxContainer.new()
	_choices.add_theme_constant_override("separation", 12)
	_choices.size_flags_horizontal = SIZE_EXPAND_FILL
	_choices_scroll.add_child(_choices)
	_choices_scroll.get_v_scroll_bar().visibility_changed.connect(func(): _fit_choices.call_deferred())
	_timer_bar = ProgressBar.new()
	_timer_bar.show_percentage = false
	_timer_bar.custom_minimum_size = Vector2(520, 6)
	_timer_bar.hide()
	cv.add_child(_timer_bar)

	_box = PanelContainer.new()
	_box.mouse_filter = MOUSE_FILTER_IGNORE
	_box.anchor_left = 0.0
	_box.anchor_right = 1.0
	_box.anchor_top = 1.0
	_box.anchor_bottom = 1.0
	_box.offset_left = 64
	_box.offset_right = -64
	_box.offset_top = -214
	_box.offset_bottom = -44
	_box.grow_vertical = GROW_DIRECTION_BEGIN  # long text grows the box upwards
	_box_style = StyleBoxFlat.new()
	_box_style.bg_color = box_color
	_box_style.set_corner_radius_all(14)
	_box_style.set_content_margin_all(24)
	_box_style.content_margin_left = 32
	_box_style.content_margin_right = 32
	_box.add_theme_stylebox_override("panel", _box_style)
	_game_layer.add_child(_box)
	var bv := VBoxContainer.new()
	bv.mouse_filter = MOUSE_FILTER_IGNORE
	_box.add_child(bv)
	_speaker = _label("", text_size - 2)
	bv.add_child(_speaker)
	_body = RichTextLabel.new()
	_body.bbcode_enabled = true
	_body.scroll_active = false
	_body.fit_content = true
	_body.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	_body.mouse_filter = MOUSE_FILTER_IGNORE
	_body.size_flags_vertical = SIZE_EXPAND_FILL
	bv.add_child(_body)
	_next_hint = _label("▼", 16, HORIZONTAL_ALIGNMENT_RIGHT)
	bv.add_child(_next_hint)

	_quick_menu = HBoxContainer.new()
	_quick_menu.anchor_left = 1.0
	_quick_menu.anchor_right = 1.0
	_quick_menu.anchor_top = 1.0
	_quick_menu.anchor_bottom = 1.0
	_quick_menu.offset_left = -470
	_quick_menu.offset_right = -64
	_quick_menu.offset_top = -40
	_quick_menu.offset_bottom = -8
	_quick_menu.alignment = BoxContainer.ALIGNMENT_END
	_game_layer.add_child(_quick_menu)
	_quick_menu.add_child(_small_button("Back", _do_rewind))
	_quick_menu.add_child(_small_button("History", _show_history))
	_auto_btn = _small_button("Auto", _toggle_auto)
	_auto_btn.toggle_mode = true
	_quick_menu.add_child(_auto_btn)
	_skip_btn = _small_button("Skip", func(): _skip = _skip_btn.button_pressed)
	_skip_btn.toggle_mode = true
	_quick_menu.add_child(_skip_btn)
	_quick_menu.add_child(_small_button("Save", _show_slots.bind(true)))
	_quick_menu.add_child(_small_button("Menu", _show_menu))

	_chapter = _label("", 48, HORIZONTAL_ALIGNMENT_CENTER)
	_chapter.set_anchors_preset(PRESET_FULL_RECT)
	_chapter.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_chapter.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_chapter.hide()
	_game_layer.add_child(_chapter)

	# Ending screen
	_end_layer = _center_layer()
	var ev := VBoxContainer.new()
	ev.add_theme_constant_override("separation", 16)
	_end_layer.add_child(ev)
	_end_kicker = _label("", 16, HORIZONTAL_ALIGNMENT_CENTER)
	_end_kicker.modulate.a = 0.7
	ev.add_child(_end_kicker)
	_end_title = _label("", 52, HORIZONTAL_ALIGNMENT_CENTER)
	_end_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ev.add_child(_end_title)
	_end_text = _label("", 22, HORIZONTAL_ALIGNMENT_CENTER)
	_end_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_end_text.custom_minimum_size.x = 720
	ev.add_child(_end_text)
	ev.add_child(_spacer(24))
	_credits_end_btn = _menu_button("Credits", _roll_credits.bind("end"))
	_credits_end_btn.size_flags_horizontal = SIZE_SHRINK_CENTER
	ev.add_child(_credits_end_btn)
	var back := _menu_button("Back to title", _show_title)
	back.name = "BackBtn"
	back.size_flags_horizontal = SIZE_SHRINK_CENTER
	ev.add_child(back)
	if exit_button:
		var lib := _menu_button("Back to library", _exit)
		lib.size_flags_horizontal = SIZE_SHRINK_CENTER
		ev.add_child(lib)

	# Credits: a column of text that rolls up the screen
	_credits_layer = Control.new()
	_full(_credits_layer)
	_credits_layer.clip_contents = true
	_credits_layer.mouse_filter = MOUSE_FILTER_IGNORE
	_credits_layer.hide()
	add_child(_credits_layer)
	_credits_box = VBoxContainer.new()
	_credits_box.add_theme_constant_override("separation", 8)
	_credits_box.mouse_filter = MOUSE_FILTER_IGNORE
	_credits_layer.add_child(_credits_box)

	# Effects
	_flash = ColorRect.new()
	_full(_flash)
	_flash.hide()
	add_child(_flash)
	_fade = ColorRect.new()
	_full(_fade)
	_fade.color = Color.BLACK
	_fade.modulate.a = 0.0
	_fade.hide()
	add_child(_fade)

	# Overlay (menus)
	_overlay = Control.new()
	_overlay.set_anchors_preset(PRESET_FULL_RECT)
	_overlay.hide()
	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(PRESET_FULL_RECT)
	_overlay.add_child(dim)
	add_child(_overlay)

	_game_layer.hide()
	_end_layer.hide()
	_title_layer.hide()


func _make_theme() -> Theme:
	var t := Theme.new()
	t.set_font_size("font_size", "Label", text_size)
	t.set_font_size("font_size", "Button", 20)
	t.set_font_size("font_size", "CheckButton", 20)
	t.set_font_size("font_size", "OptionButton", 18)
	var states := {"normal": 0.08, "hover": 0.18, "pressed": 0.28, "focus": 0.0, "disabled": 0.03}
	for s in states:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(1, 1, 1, states[s])
		sb.set_corner_radius_all(10)
		sb.set_border_width_all(1)
		sb.border_color = Color(1, 1, 1, 0.6 if s == "focus" else 0.22)
		sb.set_content_margin_all(12)
		if s == "focus":
			sb.draw_center = false
		t.set_stylebox(s, "Button", sb)
	return t


func _apply_background_quality() -> void:
	var q := background_quality
	if q == 0:
		q = 2 if OS.has_feature("web") or OS.has_feature("mobile") else 1
	match q:
		1: _bg.set_quality(1.0, 0.0)
		2: _bg.set_quality(0.75, 30.0)
		3: _bg.set_quality(0.5, 24.0)


func _full(c: Control) -> void:
	c.set_anchors_preset(PRESET_FULL_RECT)
	c.mouse_filter = MOUSE_FILTER_IGNORE


func _center_layer() -> CenterContainer:
	var c := CenterContainer.new()
	_full(c)
	add_child(c)
	return c


func _label(text: String, size_px: int, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", size_px)
	l.mouse_filter = MOUSE_FILTER_IGNORE
	return l


func _menu_button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = _t(text)
	b.custom_minimum_size = Vector2(_ui["button_w"], 46 if _ui["compact"] else 50)
	b.pressed.connect(func(): cb.call())
	return b


func _small_button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = _t(text)
	b.flat = true
	b.focus_mode = FOCUS_NONE
	b.add_theme_font_size_override("font_size", 15)
	b.modulate.a = 0.75
	b.pressed.connect(func(): cb.call())
	return b


func _spacer(h: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = h
	c.mouse_filter = MOUSE_FILTER_IGNORE
	return c

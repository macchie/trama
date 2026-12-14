@tool
extends RefCounted
## TramaPlayer's menus over the game: pause menu, save/load slots, settings
## and history. Owned by the player (`p`), drawn in its overlay layer.

var p  # TramaPlayer


func _init(player) -> void:
	p = player


func hidden() -> bool:
	return not p._overlay.visible


## Opens the overlay with a titled panel; returns the column to fill.
func open(title: String) -> VBoxContainer:
	for c in p._overlay.get_children():
		if c.name != "Dim":
			c.queue_free()
	p._overlay.show()
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	p._overlay.add_child(cc)
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.06, 0.08, 0.92)
	sb.set_corner_radius_all(14)
	sb.set_content_margin_all(18 if p._ui["compact"] else 28)
	pc.add_theme_stylebox_override("panel", sb)
	cc.add_child(pc)
	p._overlay_scroll = ScrollContainer.new()
	p._overlay_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pc.add_child(p._overlay_scroll)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10 if p._ui["compact"] else 12)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p._overlay_scroll.add_child(v)
	p._overlay_box = v
	var t: Label = p._label(p._t(title), 26 if p._ui["compact"] else 30, HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(t)
	fit.call_deferred()
	return v


func close() -> void:
	p._overlay.hide()
	for c in p._overlay.get_children():
		if c.name != "Dim":
			c.queue_free()
	if p._state == "choice" and p._choices.get_child_count() > 0:
		(p._choices.get_child(0) as Button).grab_focus.call_deferred()


func width() -> float:
	var pad := 36.0 if p._ui["compact"] else 56.0
	return p._ui["w"] - 2.0 * p._ui["margin"] - p._ui["ins"].x - p._ui["ins"].z - pad


## Caps the open menu to the screen; anything taller scrolls.
func fit() -> void:
	if p._overlay_scroll == null or not is_instance_valid(p._overlay_scroll):
		return
	var content: Vector2 = p._overlay_box.get_combined_minimum_size()
	var pad := 36.0 if p._ui["compact"] else 56.0
	var avail := Vector2(width(), p._ui["h"] - 2.0 * p._ui["margin"] - p._ui["ins"].y - p._ui["ins"].w - pad)
	p._overlay_scroll.custom_minimum_size = Vector2(minf(content.x, avail.x), minf(content.y, avail.y))


func show_menu() -> void:
	var v := open("Paused")
	var first: Button = p._menu_button("Resume", close)
	v.add_child(first)
	v.add_child(p._menu_button("Save", show_slots.bind(true)))
	v.add_child(p._menu_button("Load", show_slots.bind(false)))
	v.add_child(p._menu_button("History", show_history))
	v.add_child(p._menu_button("Settings", show_settings))
	v.add_child(p._menu_button("Title screen", p._show_title))
	if p.exit_button:
		v.add_child(p._menu_button("Back to library", p._exit))
	elif not OS.has_feature("web"):  # browsers can't be closed by the game
		v.add_child(p._menu_button("Quit", p.get_tree().quit))
	first.grab_focus.call_deferred()


## Back from a sub-menu: the pause menu in a game, nothing on the title screen.
func _back() -> Callable:
	return show_menu if p._state in ["line", "choice"] else close


func show_slots(saving: bool) -> void:
	var v := open(p._t("Save game") if saving else p._t("Load game"))
	var grid := GridContainer.new()
	grid.columns = 2 if p._ui["w"] >= 820.0 else 1
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	v.add_child(grid)
	var slot_w := minf(360.0, (width() - 12.0 * (grid.columns - 1)) / grid.columns)
	var slots: Dictionary = p._slots()
	var first: Button
	for i in range(1, p.SLOT_COUNT + 1):
		var s = slots.get(str(i))
		var b := Button.new()
		b.custom_minimum_size = Vector2(slot_w, 68 if p._ui["compact"] else 76)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.text = (p._t("Slot %d") % i) + "\n" + (("%s  ·  %s" % [s["date"], s["label"]]) if s else p._t("(empty)"))
		b.disabled = not saving and s == null
		b.pressed.connect(func():
			if saving:
				p._save_slot(i)
				show_slots(true)
				p._toast(p._t("Saved to slot %d") % i)
			else:
				p._load_slot(i))
		grid.add_child(b)
		if first == null and not b.disabled:
			first = b
	var q = slots.get("0")
	if not saving and q:
		v.add_child(p._menu_button(p._t("Quick save  ·  %s") % q["date"], p._load_slot.bind(0)))
	v.add_child(p._menu_button("Back", _back()))
	if first:
		first.grab_focus.call_deferred()


func show_settings() -> void:
	var v := open("Settings")
	var grid := GridContainer.new()
	grid.columns = 2 if p._ui["w"] >= 700.0 else 1
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 4 if grid.columns == 1 else 6)
	v.add_child(grid)
	_slider(grid, "Text speed", "text_speed", 0.0, 2.0)
	_slider(grid, "Text size", "text_scale", 0.75, 1.5)
	_slider(grid, "Auto speed", "auto_speed", 0.5, 2.0)
	_slider(grid, "Music volume", "music", 0.0, 1.0)
	_slider(grid, "Ambience volume", "ambience", 0.0, 1.0)
	_slider(grid, "Effects volume", "sfx", 0.0, 1.0)
	_check(grid, "Typing sounds", "blips")
	_check(grid, "Skip unread text too", "skip_unread")
	_check(grid, "Solid text box (high contrast)", "solid_box")
	var tts_ok := not DisplayServer.tts_get_voices().is_empty()
	_check(grid, p._t("Read text aloud") + ("" if tts_ok else p._t(" (no voices found)")), "tts")
	_check(grid, "Fullscreen", "fullscreen")
	var locales := TranslationServer.get_loaded_locales()
	if locales.size() > 0:
		grid.add_child(p._label(p._t("Language"), 20))
		var ob := OptionButton.new()
		var all := ["(default)"] + Array(locales)
		for loc in all:
			ob.add_item(p._t(loc) if loc == "(default)" else TranslationServer.get_locale_name(loc))
		ob.select(max(0, all.find(p.settings.get("locale", "(default)"))))
		ob.item_selected.connect(func(i):
			p.settings["locale"] = all[i]
			_changed())
		grid.add_child(ob)
	v.add_child(p._menu_button("Back", _back()))


func _changed() -> void:
	p._apply_settings()
	p._save_settings()


func _slider(grid: GridContainer, label: String, key: String, lo: float, hi: float) -> void:
	grid.add_child(p._label(p._t(label), 18 if p._ui["compact"] else 20))
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 0.05
	s.value = p.settings.get(key, 1.0)
	s.custom_minimum_size = Vector2(minf(260.0, width() * (0.45 if grid.columns == 2 else 1.0)), 32)
	s.value_changed.connect(func(x):
		p.settings[key] = x
		_changed())
	grid.add_child(s)


func _check(grid: GridContainer, label: String, key: String) -> void:
	grid.add_child(p._label(p._t(label), 18 if p._ui["compact"] else 20))
	var c := CheckButton.new()
	c.button_pressed = p.settings.get(key, false)
	c.toggled.connect(func(on):
		p.settings[key] = on
		_changed())
	grid.add_child(c)


func show_history() -> void:
	var panel := open("History")
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.scroll_following = true
	rt.custom_minimum_size = Vector2(minf(760.0, width()), minf(440.0, p._ui["h"] * 0.55))
	rt.add_theme_font_size_override("normal_font_size", int(p._text_size() * 0.8))
	rt.add_theme_font_size_override("italics_font_size", int(p._text_size() * 0.8))
	for e in p._log:
		if e["text"] == "":
			continue
		if e["speaker"] != "":
			rt.append_text("[color=#%s][b]%s[/b][/color]\n" % [e["color"], e["speaker"]])
		rt.append_text(e["text"] + "\n\n")
	if p._log.is_empty():
		rt.append_text("[i]%s[/i]" % p._t("Nothing yet."))
	panel.add_child(rt)
	panel.add_child(p._menu_button("Close", close))

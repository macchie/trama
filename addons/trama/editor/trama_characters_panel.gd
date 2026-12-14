@tool
extends VBoxContainer
## "Characters" tab: declare speakers. In lines, write "id: text" (or the
## full name); the player shows the display name in the character's colour
## and plays typing blips at the chosen pitch (0 = silent).

const MoodControls := preload("res://addons/trama/editor/trama_mood_controls.gd")

var ed
var _list: VBoxContainer


func setup(editor) -> void:
	ed = editor
	size_flags_vertical = SIZE_EXPAND_FILL
	var info := Label.new()
	info.text = "Write lines as  id: text  (or Name: text). Declared characters get their colour, display name and typing sound in the game; any declared name counts as a speaker, however many words it has."
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.modulate.a = 0.7
	add_child(info)
	var bar := HBoxContainer.new()
	add_child(bar)
	var add := Button.new()
	add.text = "+ Add character"
	add.pressed.connect(func():
		ed.story.characters.append({"id": "new_%d" % (ed.story.characters.size() + 1), "name": "", "color": "#9fd3ff", "blip": 64})
		ed.commit("Add character")
		refresh())
	bar.add_child(add)
	var scan := Button.new()
	scan.text = "Add speakers found in text"
	scan.tooltip_text = "Declares every \"Name:\" used in scene lines that isn't a character yet"
	scan.pressed.connect(_scan)
	bar.add_child(scan)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(sc)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = SIZE_EXPAND_FILL
	sc.add_child(_list)
	ed.story_changed.connect(func(): if is_visible_in_tree() and not _editing: refresh())
	visibility_changed.connect(func(): if is_visible_in_tree(): refresh())


var _editing := false


func refresh() -> void:
	if ed.story == null:
		return
	for c in _list.get_children():
		c.queue_free()
	var head := HBoxContainer.new()
	for t in [["id (in lines)", 110], ["Display name", 130], ["Colour", 50], ["Blip", 70]]:
		var l := Label.new()
		l.text = t[0]
		l.custom_minimum_size.x = t[1]
		l.modulate.a = 0.6
		head.add_child(l)
	_list.add_child(head)
	for ch in ed.story.characters:
		_list.add_child(_row(ch))


func _row(ch: Dictionary) -> HBoxContainer:
	var h := HBoxContainer.new()
	var id := LineEdit.new()
	id.text = ch.get("id", "")
	id.custom_minimum_size.x = 110
	id.text_changed.connect(func(t): _set_field(ch, "id", t.strip_edges()))
	h.add_child(id)
	var nm := LineEdit.new()
	nm.text = ch.get("name", "")
	nm.placeholder_text = "same as id"
	nm.custom_minimum_size.x = 130
	nm.size_flags_horizontal = SIZE_EXPAND_FILL
	nm.text_changed.connect(func(t): _set_field(ch, "name", t))
	h.add_child(nm)
	var cp := ColorPickerButton.new()
	cp.color = Color(ch.get("color", "#ffffff"))
	cp.edit_alpha = false
	cp.custom_minimum_size = Vector2(50, 24)
	cp.color_changed.connect(func(c): _set_field(ch, "color", "#" + c.to_html(false)))
	h.add_child(cp)
	var bl := SpinBox.new()
	bl.min_value = 0
	bl.max_value = 96
	bl.value = ch.get("blip", 64)
	bl.tooltip_text = "Typing sound pitch as a MIDI note (60 = middle C, 0 = silent)"
	bl.value_changed.connect(func(x): _set_field(ch, "blip", int(x)))
	h.add_child(bl)
	var pics := Button.new()
	var n: int = ch.get("portraits", {}).size()
	pics.text = "Portraits (%d)" % n if n > 0 else "Portraits…"
	pics.tooltip_text = "Pictures of this character for @show (one per expression: default, happy, sad…)"
	pics.pressed.connect(_edit_portraits.bind(ch, pics))
	h.add_child(pics)
	var del := Button.new()
	del.text = "✕"
	del.flat = true
	del.pressed.connect(func():
		ed.story.characters.erase(ch)
		ed.commit("Delete character")
		refresh())
	h.add_child(del)
	return h


## A small window listing the character's portraits: expression, picture.
func _edit_portraits(ch: Dictionary, button: Button) -> void:
	var win := AcceptDialog.new()
	win.title = "Portraits of %s" % ch.get("id", "")
	win.ok_button_text = "Done"
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(560, 0)
	win.add_child(v)
	var info := Label.new()
	info.text = "In a scene:  @show %s [expression] [left|center|right]  ·  @hide %s\nThe \"default\" expression is the one @show uses when none is named." % [ch.get("id", ""), ch.get("id", "")]
	info.modulate.a = 0.7
	v.add_child(info)
	var rows := VBoxContainer.new()
	v.add_child(rows)
	var build := func(rebuild: Callable):
		for c in rows.get_children():
			c.queue_free()
		var portraits: Dictionary = ch.get("portraits", {})
		for expr in portraits.keys():
			var r := HBoxContainer.new()
			var name := LineEdit.new()
			name.text = expr
			name.custom_minimum_size.x = 120
			name.text_submitted.connect(func(t): _rename_portrait(ch, expr, t.strip_edges(), rebuild))
			name.focus_exited.connect(func(): _rename_portrait(ch, expr, name.text.strip_edges(), rebuild))
			r.add_child(name)
			var file := MoodControls._file_control(str(portraits[expr]), func(p):
				ch["portraits"][expr] = p
				_commit_portraits(button, ch), TramaMoods.IMAGE_EXTENSIONS, "res://art/name.png", "Choose a picture", "Remove the picture")
			file.size_flags_horizontal = SIZE_EXPAND_FILL
			r.add_child(file)
			var del := Button.new()
			del.text = "Delete"
			del.flat = true
			del.pressed.connect(func():
				ch["portraits"].erase(expr)
				if ch["portraits"].is_empty():
					ch.erase("portraits")
				_commit_portraits(button, ch)
				rebuild.call(rebuild))
			r.add_child(del)
			rows.add_child(r)
	var add := Button.new()
	add.text = "+ Expression"
	add.pressed.connect(func():
		if not ch.has("portraits"):
			ch["portraits"] = {}
		var nm := "default" if not ch["portraits"].has("default") else "expression_%d" % ch["portraits"].size()
		ch["portraits"][nm] = ""
		_commit_portraits(button, ch)
		build.call(build))
	v.add_child(add)
	build.call(build)
	win.confirmed.connect(win.queue_free)
	win.canceled.connect(win.queue_free)
	add_child(win)
	win.popup_centered()


func _rename_portrait(ch: Dictionary, old: String, new_name: String, rebuild: Callable) -> void:
	if new_name == "" or new_name == old or not ch.get("portraits", {}).has(old) or ch["portraits"].has(new_name):
		return
	ch["portraits"][new_name] = ch["portraits"][old]
	ch["portraits"].erase(old)
	ed.commit("Rename portrait")
	rebuild.call(rebuild)


func _commit_portraits(button: Button, ch: Dictionary) -> void:
	var n: int = ch.get("portraits", {}).size()
	button.text = "Portraits (%d)" % n if n > 0 else "Portraits…"
	ed.commit("Edit portraits")


func _set_field(ch: Dictionary, key: String, value) -> void:
	ch[key] = value
	_editing = true
	ed.commit("Edit character", true)
	_editing = false


func _scan() -> void:
	var known := {}
	for ch in ed.story.characters:
		known[ch.get("id", "")] = true
		known[ch.get("name", "")] = true
	var re := RegEx.create_from_string("^([^:\\[\\]{}>@#]{1,40}):\\s")
	var added := 0
	for d in ed.story.nodes.values():
		for l in d.get("lines", []):
			var m := re.search(l["text"].strip_edges())
			if m == null:
				continue
			var n := m.get_string(1).strip_edges()
			if known.has(n) or n.split(" ", false).size() > 3:
				continue
			known[n] = true
			var hue := float(abs(n.hash()) % 360) / 360.0
			ed.story.characters.append({"id": n, "name": "", "color": "#" + Color.from_hsv(hue, 0.35, 1.0).to_html(false), "blip": 52 + abs(n.hash()) % 24})
			added += 1
	if added > 0:
		ed.commit("Add characters from text")
	refresh()

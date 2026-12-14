@tool
extends PopupPanel
## Visual mood picker: every mood as a small animated background, grouped
## (Feelings, Mind, Wonder, Action & fun, Places, then the project's own
## moods), with a search box. With "Listen" on, resting the mouse on a mood
## plays its music and ambience. One gallery is shared by the whole editor:
## call open_for() with the current mood and a callback.

const TILE := Vector2(138, 112)
const THUMB := Vector2(130, 70)

## Remembered while the editor runs.
static var listen := false

var _search: LineEdit
var _list: VBoxContainer
var _scroll: ScrollContainer
var _empty_btn: Button
var _listen_btn: CheckButton
var _tiles: Array = []  # [{mood, button, group}]
var _groups: Array = []  # [{label, grid}]
var _callback: Callable
var _current := ""
var _hover := ""
var _hover_timer: Timer
var _dir: TramaAudioDirector


func _init() -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	_search = LineEdit.new()
	_search.placeholder_text = "Search moods (name or use: \"sea\", \"memories\", \"fight\"…)"
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.clear_button_enabled = true
	_search.text_changed.connect(func(_t): _filter())
	_search.text_submitted.connect(func(_t): _pick_first())
	top.add_child(_search)
	_listen_btn = CheckButton.new()
	_listen_btn.text = "Listen"
	_listen_btn.tooltip_text = "Rest the mouse on a mood to hear its music and ambience"
	_listen_btn.button_pressed = listen
	_listen_btn.toggled.connect(func(on):
		listen = on
		if not on:
			_release_audio())
	top.add_child(_listen_btn)
	_empty_btn = Button.new()
	_empty_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_empty_btn.pressed.connect(func(): _choose(""))
	v.add_child(_empty_btn)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.custom_minimum_size = Vector2(TILE.x * 5 + 40, 470)
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_list)
	_hover_timer = Timer.new()
	_hover_timer.one_shot = true
	_hover_timer.wait_time = 0.35
	_hover_timer.timeout.connect(_play_hover)
	add_child(_hover_timer)
	popup_hide.connect(func():
		_release_audio()
		_callback = Callable())


## Opens next to `anchor` (a screen rect). `empty_label` names the "no mood"
## choice ("" to hide it). `on_pick(mood)` gets "" for that choice.
func open_for(anchor: Rect2, current: String, empty_label: String, on_pick: Callable) -> void:
	_callback = on_pick
	_current = current
	_build()
	_empty_btn.visible = empty_label != ""
	_empty_btn.text = ("✓  " if current == "" else "     ") + empty_label
	_search.text = ""
	_filter()
	reset_size()
	var sz := Vector2i(get_contents_minimum_size()) + Vector2i(16, 16)
	var screen := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
	var pos := Vector2i(anchor.position) + Vector2i(0, int(anchor.size.y) + 2)
	pos.x = clampi(pos.x, screen.position.x, screen.end.x - sz.x)
	if pos.y + sz.y > screen.end.y:
		pos.y = maxi(screen.position.y, int(anchor.position.y) - sz.y - 2)
	popup(Rect2i(pos, sz))
	_search.grab_focus()
	# bring the current mood into view
	for t in _tiles:
		if t["mood"] == current:
			_scroll.ensure_control_visible.call_deferred(t["button"])


## A 3-colour gradient of a preset's background, for buttons and nodes.
static func swatch(preset: Dictionary, w := 26, h := 14) -> GradientTexture2D:
	var bg: Dictionary = preset.get("bg", {})
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	g.colors = PackedColorArray([Color(bg.get("a", Color.BLACK)), Color(bg.get("b", Color.GRAY)), Color(bg.get("c", Color.WHITE))])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = w
	t.height = h
	t.fill_to = Vector2(1, 0.35)
	return t


func _build() -> void:
	for c in _list.get_children():
		c.queue_free()
	_tiles = []
	_groups = []
	var all := TramaMoods.names()
	var placed := {}
	var groups := []
	for g in TramaMoods.GROUPS:
		groups.append([g[0], g[1].filter(func(m): return all.has(m))])
		for m in g[1]:
			placed[m] = true
	var rest := all.filter(func(m): return not placed.has(m))
	if not rest.is_empty():
		groups.append(["Project moods", rest])
	for g in groups:
		var head := Label.new()
		head.text = str(g[0]).to_upper()
		head.modulate.a = 0.6
		_list.add_child(head)
		var grid := HFlowContainer.new()
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_list.add_child(grid)
		_groups.append({"label": head, "grid": grid})
		for m in g[1]:
			var b := _tile(m)
			grid.add_child(b)
			_tiles.append({"mood": m, "button": b, "text": (m + " " + TramaMoods.describe(m) + " " + str(g[0])).to_lower()})


func _tile(mood: String) -> Button:
	var b := Button.new()
	b.custom_minimum_size = TILE
	b.toggle_mode = true
	b.button_pressed = mood == _current
	b.tooltip_text = "%s: %s" % [mood, TramaMoods.describe(mood)]
	b.focus_mode = Control.FOCUS_ALL
	var p := TramaMoods.get_preset(mood)
	var bg := TramaBackground.new()
	bg.force_redraw = true
	bg.position = Vector2(4, 4)
	bg.size = THUMB
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(bg)
	bg.apply(p.get("bg", {}), true)
	var name := Label.new()
	name.text = mood
	name.position = Vector2(6, THUMB.y + 6)
	name.size = Vector2(THUMB.x, 18)
	name.clip_text = true
	name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(name)
	var desc := Label.new()
	desc.text = TramaMoods.describe(mood)
	desc.position = Vector2(6, THUMB.y + 22)
	desc.size = Vector2(THUMB.x, 14)
	desc.clip_text = true
	desc.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	desc.add_theme_font_size_override("font_size", 11)
	desc.modulate.a = 0.6
	desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(desc)
	b.pressed.connect(func(): _choose(mood))
	b.mouse_entered.connect(func():
		_hover = mood
		if listen:
			_hover_timer.start())
	b.focus_entered.connect(func():
		_hover = mood
		if listen:
			_hover_timer.start())
	return b


func _filter() -> void:
	var q := _search.text.strip_edges().to_lower()
	for t in _tiles:
		t["button"].visible = q == "" or t["text"].find(q) != -1
	for g in _groups:
		var any := false
		for c in g["grid"].get_children():
			if c.visible:
				any = true
				break
		g["label"].visible = any
		g["grid"].visible = any


func _pick_first() -> void:
	for t in _tiles:
		if t["button"].visible:
			_choose(t["mood"])
			return


func _choose(mood: String) -> void:
	var cb := _callback
	hide()
	if cb.is_valid():
		cb.call(mood)


func _play_hover() -> void:
	if not listen or _hover == "" or not visible:
		return
	if _dir == null:
		TramaAudio.editor_acquire()
		_dir = TramaAudioDirector.new()
		_dir.editor_preview = true
		add_child(_dir)
		TramaAudioDirector.set_volumes(0.8, 0.8, 0.8)
		_dir.apply(TramaMoods.get_preset(_hover), 0.0, true)
	else:
		_dir.apply(TramaMoods.get_preset(_hover), 0.4)


func _release_audio() -> void:
	_hover_timer.stop()
	if _dir:
		_dir.stop_all()
		_dir.queue_free()
		_dir = null
		TramaAudio.editor_release.call_deferred()

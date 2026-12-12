class_name TramaLibrary
extends Control
## A shelf of interactive stories: the main menu of a game that ships more
## than one Trama story. Drop it in a scene, point stories_folder at the
## folder that holds the stories (.json, sub-folders included) and make it
## the main scene.
##
## The library is deliberately neutral: it doesn't use the stories' moods.
## Its look comes from the project's Theme (fonts, buttons, labels, the
## Theme set on this node or on the project) plus a few properties:
## background colour or image, accent colour, card colour and an optional
## music file. To restyle the cards completely, add a "LibraryCard" type
## (a Button variation: normal/hover/pressed/focus styleboxes) to the Theme.
##
## Each story gets a card: its cover image (Story ▸ Library Cover Image… in
## the editor, or "cover:" in the text format) or a generated typographic
## cover, title, description, language, number of endings, estimated length,
## endings discovered and a New / In progress / Completed badge. Picking a
## card opens the story in a TramaPlayer; its "Library" button comes back.
##
## Files that other stories reach through Jump or Call nodes (chapters) are
## not listed on their own.

## Emitted when a story is opened / closed.
signal story_opened(path: String)
signal story_closed(path: String)

const CARD_TYPE := "LibraryCard"
const UI := {
	"it": {
		"Library": "Biblioteca", "%d interactive stories": "%d racconti interattivi",
		"1 interactive story": "1 racconto interattivo", "Quit": "Esci",
		"No stories found in %s": "Nessuna storia trovata in %s",
		"%d endings": "%d finali", "1 ending": "1 finale", "~%d min": "~%d min",
		"Endings discovered: %d / %d": "Finali scoperti: %d / %d", "In progress": "In corso",
		"Completed": "Completato", "New": "Nuovo",
	},
}
const LANGUAGES := {"it": "Italiano", "en": "English", "fr": "Français", "de": "Deutsch",
	"es": "Español", "pt": "Português", "ja": "日本語", "zh": "中文"}

## Folder with the story files. Sub-folders are scanned too.
@export_dir var stories_folder := "res://stories"
## Heading of the library. Empty = "Library" in the interface language.
@export var library_title := ""
## Line under the heading. Empty = the number of stories.
@export var subtitle := ""
## Language of the library's own labels ("" = the system language).
@export var ui_locale := ""
## Most cards per row on wide screens.
@export_range(1, 6) var max_columns := 3
## Optional scene with a TramaPlayer at its root, to open stories with your
## own player settings (theme, text speed...). Empty = a default TramaPlayer.
@export var player_scene: PackedScene
@export var responsive := true
@export_group("Look")
@export var background_color := Color(0.075, 0.08, 0.095)
## Optional background image (covers the screen; the colour shows through
## transparent parts).
@export var background_image: Texture2D
## Colour of focus borders, badges and progress bars.
@export var accent_color := Color(0.95, 0.78, 0.45)
@export var card_color := Color(1, 1, 1, 0.06)
## Saturation and brightness of the generated covers (the hue comes from
## each story's title).
@export_range(0, 1) var cover_saturation := 0.35
@export_range(0, 1) var cover_value := 0.42
@export_group("Audio")
## Optional music for the shelf (stops while a story plays).
@export var music: AudioStream
@export_range(0, 1) var music_volume := 0.6

var entries: Array = []  # [{path, title, description, locale, cover, endings, words, minutes}]

var _bg: ColorRect
var _bg_image: TextureRect
var _shelf: MarginContainer
var _grid: GridContainer
var _scroll: ScrollContainer
var _heading: Label
var _sub: Label
var _quit: Button
var _music: AudioStreamPlayer
var _player: Node
var _cards: Array = []
var _last_opened := ""


## A generated cover: a two-tone gradient from the title's hue, thin
## diagonal lines and the title's initial.
class Cover extends Control:
	var base := Color.GRAY
	var initial := ""
	var font_px := 72

	func _draw() -> void:
		var top := base.lightened(0.12)
		var bottom := base.darkened(0.35)
		var steps := 24
		for i in steps:
			var y0 := size.y * i / steps
			draw_rect(Rect2(0, y0, size.x, size.y / steps + 1.0), top.lerp(bottom, float(i) / (steps - 1)))
		var line := Color(1, 1, 1, 0.05)
		var gap := 18.0
		var x := -size.y
		while x < size.x:
			draw_line(Vector2(x, size.y), Vector2(x + size.y, 0), line, 2.0)
			x += gap
		var font := get_theme_default_font()
		if font and initial != "":
			var px := int(minf(font_px, size.y * 0.6))
			var ts := font.get_string_size(initial, HORIZONTAL_ALIGNMENT_LEFT, -1, px)
			draw_string(font, Vector2(size.x - ts.x - 20.0, size.y - 18.0), initial,
				HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(1, 1, 1, 0.22))


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	# the library itself must not catch clicks: the story player opened on top
	# of it reads them in _unhandled_input (cards are buttons and get theirs)
	mouse_filter = MOUSE_FILTER_IGNORE
	_configure_window()
	_bg = ColorRect.new()
	_bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_bg.color = background_color
	_bg.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_bg)
	if background_image:
		_bg_image = TextureRect.new()
		_bg_image.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		_bg_image.texture = background_image
		_bg_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_bg_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		_bg_image.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(_bg_image)
	_build_shelf()
	if music:
		_music = AudioStreamPlayer.new()
		_music.stream = music
		_music.volume_db = linear_to_db(maxf(music_volume, 0.0001))
		if _music.stream is AudioStreamOggVorbis or _music.stream is AudioStreamMP3:
			_music.stream.loop = true
		add_child(_music)
		_music.play()
	get_viewport().size_changed.connect(func():
		_configure_window()
		_layout.call_deferred())
	refresh()


## Scans stories_folder again and rebuilds the cards.
func refresh() -> void:
	entries = scan(stories_folder)
	for c in _grid.get_children():
		c.queue_free()
	_cards.clear()
	var n := entries.size()
	_heading.text = library_title if library_title != "" else _t("Library")
	_sub.text = subtitle if subtitle != "" else (_t("1 interactive story") if n == 1 else _t("%d interactive stories") % n)
	if n == 0:
		var l := _label(_t("No stories found in %s") % stories_folder, 20)
		l.modulate.a = 0.7
		_grid.add_child(l)
		return
	for e in entries:
		var card := _card(e)
		_grid.add_child(card)
		_cards.append(card)
	_layout.call_deferred()
	var target := _last_opened if _last_opened != "" else str(entries[0]["path"])
	for c in _cards:
		if c.get_meta("path") == target:
			c.grab_focus.call_deferred()


## Every story in a folder (recursively) that isn't a chapter of another one.
static func scan(folder: String) -> Array:
	var files: Array = []
	_collect(folder, files)
	var stories := {}
	var reached := {}
	for f in files:
		var s := TramaStory.load_file(f)
		if s == null:
			continue
		stories[f] = s
		for d in s.nodes.values():
			if d["type"] in ["jump", "call"] and str(d.get("story", "")) != "":
				reached[str(d["story"])] = true
	var out: Array = []
	for f in stories:
		if not reached.has(f):
			out.append(_describe(stories[f]))
	out.sort_custom(func(a, b): return str(a["title"]).naturalnocasecmp_to(str(b["title"])) < 0)
	return out


static func _collect(dir: String, out: Array) -> void:
	var da := DirAccess.open(dir)
	if da == null:
		return
	for f in da.get_files():
		var p := dir.path_join(f)
		if f.get_extension() == "json" and TramaStory.is_story_file(p):
			out.append(p)
	for sub in da.get_directories():
		if not sub.begins_with("."):
			_collect(dir.path_join(sub), out)


static func _describe(s: TramaStory) -> Dictionary:
	# length: the longest of the shortest routes to each ending (a full
	# playthrough, roughly), read at 180 words per minute
	var ex := TramaExplorer.new()
	ex.max_states = 1500
	var rep := ex.explore(s)
	var words: int = int(rep.get("max_words", 0))
	var endings := []
	var seen := {}
	var queue := [s.path]
	while not queue.is_empty():
		var p: String = queue.pop_back()
		if seen.has(p):
			continue
		seen[p] = true
		var st := s if p == s.path else TramaStory.load_file(p)
		if st == null:
			continue
		for e in st.get_endings():
			endings.append(p + ":" + e)
		for d in st.nodes.values():
			if d["type"] in ["jump", "call"] and str(d.get("story", "")) != "":
				queue.append(d["story"])
	return {"path": s.path, "title": s.get_title(), "description": s.description, "locale": s.locale,
		"cover": s.cover, "endings": endings, "words": words, "minutes": maxi(1, int(round(words / 180.0)))}


## Opens a story in a player. Called by the cards; usable from code too.
func open_story(path: String) -> void:
	if _player:
		return
	_last_opened = path
	_player = player_scene.instantiate() if player_scene else TramaPlayer.new()
	_player.story_path = path
	_player.exit_button = true
	_player.exit_requested.connect(_close_story, CONNECT_DEFERRED)
	var tw := create_tween()
	tw.tween_property(_shelf, "modulate:a", 0.0, 0.25)
	if _music:
		tw.parallel().tween_property(_music, "volume_db", -60.0, 0.25)
	await tw.finished
	if _music:
		_music.stop()
	_shelf.hide()
	add_child(_player)
	_player.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	story_opened.emit(path)


func _close_story() -> void:
	if _player == null:
		return
	var path: String = _player.story_path
	_player.queue_free()
	_player = null
	await get_tree().process_frame
	_configure_window()
	_shelf.show()
	_shelf.modulate.a = 0.0
	refresh()
	create_tween().tween_property(_shelf, "modulate:a", 1.0, 0.35)
	if _music:
		_music.volume_db = linear_to_db(maxf(music_volume, 0.0001))
		_music.play()
	story_closed.emit(path)


# --- interface ------------------------------------------------------------------------

func _build_shelf() -> void:
	_shelf = MarginContainer.new()
	_shelf.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_shelf.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_shelf)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_shelf.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = SIZE_EXPAND_FILL
	head.add_child(titles)
	_heading = _label("", 44)
	titles.add_child(_heading)
	_sub = _label("", 18)
	_sub.modulate.a = 0.65
	titles.add_child(_sub)
	if not OS.has_feature("web"):
		_quit = Button.new()
		_quit.text = _t("Quit")
		_quit.flat = true
		_quit.size_flags_vertical = SIZE_SHRINK_BEGIN
		_quit.pressed.connect(func(): get_tree().quit())
		head.add_child(_quit)
	var gap := Control.new()
	gap.custom_minimum_size.y = 14
	v.add_child(gap)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(_scroll)
	_grid = GridContainer.new()
	_grid.size_flags_horizontal = SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 18)
	_grid.add_theme_constant_override("v_separation", 18)
	_scroll.add_child(_grid)


## The Theme in use that defines the "LibraryCard" type (or null).
func _card_theme() -> Theme:
	var node: Control = self
	while node:
		if node.theme and node.theme.has_stylebox("normal", CARD_TYPE):
			return node.theme
		node = node.get_parent() as Control
	var pt := ThemeDB.get_project_theme()
	return pt if pt != null and pt.has_stylebox("normal", CARD_TYPE) else null


func _card(e: Dictionary) -> Button:
	var b := Button.new()
	b.set_meta("path", e["path"])
	b.focus_mode = FOCUS_ALL
	b.clip_contents = true
	b.theme_type_variation = CARD_TYPE
	var ct := _card_theme()
	if ct:
		# read the styles directly: works whether or not the Theme declares
		# LibraryCard as a Button variation
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			if ct.has_stylebox(st, CARD_TYPE):
				b.add_theme_stylebox_override(st, ct.get_stylebox(st, CARD_TYPE))
	else:
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = card_color if st == "normal" else card_color.lightened(0.06) * Color(1, 1, 1, 1.6)
			sb.set_corner_radius_all(12)
			if st in ["hover", "focus"]:
				sb.border_color = accent_color if st == "focus" else Color(accent_color, 0.45)
				sb.set_border_width_all(2)
				if st == "focus":
					sb.draw_center = false
			b.add_theme_stylebox_override(st, sb)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	v.add_theme_constant_override("separation", 6)
	v.mouse_filter = MOUSE_FILTER_IGNORE
	b.add_child(v)

	var cover_box := Control.new()
	cover_box.custom_minimum_size.y = 150
	cover_box.clip_contents = true
	cover_box.mouse_filter = MOUSE_FILTER_IGNORE
	v.add_child(cover_box)
	var tex: Texture2D = null
	if str(e["cover"]) != "" and ResourceLoader.exists(e["cover"]):
		tex = load(e["cover"]) as Texture2D
	if tex:
		var tr := TextureRect.new()
		tr.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.mouse_filter = MOUSE_FILTER_IGNORE
		cover_box.add_child(tr)
	else:
		var c := Cover.new()
		c.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		c.mouse_filter = MOUSE_FILTER_IGNORE
		var h := float(absi(hash(str(e["title"]))) % 360) / 360.0
		c.base = Color.from_hsv(h, cover_saturation, cover_value)
		c.initial = str(e["title"]).strip_edges().left(1).to_upper()
		cover_box.add_child(c)

	var found := 0
	for id in TramaPlayer.endings_found(e["path"]):
		if e["endings"].has(id):
			found += 1
	var total: int = e["endings"].size()
	var badge := ""
	if TramaPlayer.has_save(e["path"]):
		badge = _t("In progress")
	elif total > 0 and found == total:
		badge = _t("Completed")
	elif found == 0:
		badge = _t("New")
	if badge != "":
		var bl := _label(badge, 13)
		var bs := StyleBoxFlat.new()
		bs.bg_color = Color(0, 0, 0, 0.55)
		bs.border_color = Color(accent_color, 0.8)
		bs.border_width_left = 3
		bs.set_corner_radius_all(6)
		bs.content_margin_left = 8
		bs.content_margin_right = 8
		bs.content_margin_top = 2
		bs.content_margin_bottom = 2
		bl.add_theme_stylebox_override("normal", bs)
		bl.add_theme_color_override("font_color", Color(1, 1, 1, 0.95))
		bl.position = Vector2(10, 10)
		cover_box.add_child(bl)

	var inner := MarginContainer.new()
	inner.mouse_filter = MOUSE_FILTER_IGNORE
	inner.size_flags_vertical = SIZE_EXPAND_FILL
	for side in ["left", "right"]:
		inner.add_theme_constant_override("margin_" + side, 16)
	inner.add_theme_constant_override("margin_bottom", 14)
	v.add_child(inner)
	var iv := VBoxContainer.new()
	iv.mouse_filter = MOUSE_FILTER_IGNORE
	iv.add_theme_constant_override("separation", 4)
	inner.add_child(iv)
	var title := _label(e["title"], 24)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	iv.add_child(title)
	var meta := PackedStringArray()
	meta.append(LANGUAGES.get(str(e["locale"]).left(2), str(e["locale"])))
	if total > 0:
		meta.append(_t("1 ending") if total == 1 else _t("%d endings") % total)
	meta.append(_t("~%d min") % e["minutes"])
	var ml := _label("  ·  ".join(meta), 14)
	ml.modulate.a = 0.6
	iv.add_child(ml)
	if str(e["description"]) != "":
		var d := _label(e["description"], 16)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.max_lines_visible = 4
		d.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		d.modulate.a = 0.85
		d.size_flags_vertical = SIZE_EXPAND_FILL
		iv.add_child(d)
	if total > 0:
		var pl := _label(_t("Endings discovered: %d / %d") % [found, total], 14)
		pl.modulate.a = 0.6
		iv.add_child(pl)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size.y = 4
		bar.max_value = total
		bar.value = found
		bar.mouse_filter = MOUSE_FILTER_IGNORE
		var bg_sb := StyleBoxFlat.new()
		bg_sb.bg_color = Color(0.5, 0.5, 0.5, 0.25)
		bg_sb.set_corner_radius_all(2)
		var fill := StyleBoxFlat.new()
		fill.bg_color = accent_color
		fill.set_corner_radius_all(2)
		bar.add_theme_stylebox_override("background", bg_sb)
		bar.add_theme_stylebox_override("fill", fill)
		iv.add_child(bar)
	b.pressed.connect(open_story.bind(e["path"]))
	return b


func _layout() -> void:
	if _grid == null:
		return
	var w := size.x
	var compact := w < 760.0
	var m := 20.0 if compact else 56.0
	for side in ["left", "right"]:
		_shelf.add_theme_constant_override("margin_" + side, int(m))
	_shelf.add_theme_constant_override("margin_top", 24 if compact else 44)
	_shelf.add_theme_constant_override("margin_bottom", 16 if compact else 32)
	_heading.add_theme_font_size_override("font_size", 34 if compact else 44)
	var avail := w - 2.0 * m - 12.0
	var cols := clampi(int((avail + 18.0) / 330.0), 1, max_columns)
	_grid.columns = cols
	var cw := floorf((avail - 18.0 * (cols - 1)) / cols)
	for c in _cards:
		c.custom_minimum_size = Vector2(cw, 380 if not compact else 360)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout.call_deferred()


func _configure_window() -> void:
	if not responsive or not is_inside_tree():
		return
	var win := get_window()
	var phys := Vector2(win.size)
	if phys.x <= 0 or phys.y <= 0:
		return
	var mobile := OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")
	var short := 520.0 if mobile else 720.0
	var long := short * 16.0 / 9.0
	win.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	win.content_scale_size = Vector2i(int(short), int(long)) if phys.y > phys.x else Vector2i(int(long), int(short))


func _t(text: String) -> String:
	var loc := ui_locale if ui_locale != "" else TranslationServer.get_locale()
	return UI.get(loc.left(2), {}).get(text, text)


func _label(text: String, px: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", px)
	l.mouse_filter = MOUSE_FILTER_IGNORE
	return l

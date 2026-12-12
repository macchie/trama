class_name TramaLibrary
extends Control
## A shelf of interactive stories: the main menu of a game that ships more
## than one Trama story. Drop it in a scene, point stories_folder at the
## folder that holds the stories (.json, sub-folders included) and make it
## the main scene.
##
## Neutral on purpose: it doesn't use the stories' moods. Its look comes from
## the project's Theme (fonts, text colours) plus a few properties: background
## colour or image, accent colour, card colour, optional music. To restyle the
## cards completely, add a "LibraryCard" type (normal / hover / pressed /
## focus styleboxes) to the Theme.
##
## - A "Resume" banner at the top reopens the last story in progress where
##   the player left it.
## - Each story gets a card: its cover image (Story ▸ Library Cover Image…,
##   or "cover:" in the text format) or a generated cover, title, language,
##   endings, estimated length, description, endings discovered and a
##   New / In progress / Completed badge.
## - Responsive: a grid on wide screens, a list on phones (list_breakpoint),
##   safe areas respected. Touch: drag anywhere to scroll; a tap opens a story
##   only if the finger didn't move. Mouse wheel, keyboard and gamepad work.
## - Files reached by another story's Jump or Call nodes (chapters) are not
##   listed on their own.

## Emitted when a story is opened / closed.
signal story_opened(path: String)
signal story_closed(path: String)

const CARD_TYPE := "LibraryCard"
const UI := {
	"it": {
		"Library": "Biblioteca", "%d interactive stories": "%d racconti interattivi",
		"1 interactive story": "1 racconto interattivo", "Quit": "Esci",
		"No stories found in %s": "Nessuna storia trovata in %s",
		"Add story files (.json) to this folder.": "Aggiungi dei file di storia (.json) in questa cartella.",
		"%d endings": "%d finali", "1 ending": "1 finale", "~%d min": "~%d min",
		"%d / %d endings": "%d / %d finali", "In progress": "In corso",
		"Completed": "Completato", "New": "Nuovo", "CONTINUE READING": "CONTINUA A LEGGERE",
		"Resume": "Riprendi", "All stories": "Tutte le storie",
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
## Below this width (in canvas units) cards become a one-column list.
@export var list_breakpoint := 600.0
## Card entrance and hover animations.
@export var animations := true
## Optional scene with a TramaPlayer at its root, to open stories with your
## own player settings (theme, text speed...). Empty = a default TramaPlayer.
@export var player_scene: PackedScene
@export var responsive := true
@export_group("Look")
@export var background_color := Color(0.075, 0.08, 0.095)
## Optional background image (covers the screen).
@export var background_image: Texture2D
## Colour of focus borders, badges, progress bars and the Resume button.
@export var accent_color := Color(0.95, 0.78, 0.45)
@export var card_color := Color(1, 1, 1, 0.06)
## Saturation and brightness of the generated covers (the hue and the
## pattern come from each story's title).
@export_range(0, 1) var cover_saturation := 0.38
@export_range(0, 1) var cover_value := 0.45
@export_group("Audio")
## Optional music for the shelf (stops while a story plays).
@export var music: AudioStream
@export_range(0, 1) var music_volume := 0.6

var entries: Array = []  # [{path, title, description, locale, cover, endings, words, minutes}]

static var _cache := {}  # path -> description (the length estimate runs the explorer)

var _backdrop: Control
var _shelf: MarginContainer
var _scroll: ScrollContainer
var _page: VBoxContainer
var _heading: Label
var _sub: Label
var _quit: Button
var _hero_slot: VBoxContainer
var _section: Label
var _grid: GridContainer
var _music: AudioStreamPlayer
var _player: Node
var _cards: Array = []
var _last_opened := ""
var _list_mode := false
var _press_scroll := 0
var _layout_queued := false


## Background: the colour (or image) with a soft glow of the accent colour
## and a gentle darkening towards the bottom (smooth gradient textures).
class Backdrop extends Control:
	var base := Color.BLACK
	var accent := Color.WHITE
	var image: Texture2D
	var _glow: GradientTexture2D
	var _fade: GradientTexture2D

	func _ready() -> void:
		var g := Gradient.new()
		g.set_color(0, Color(accent, 0.13))
		g.set_color(1, Color(accent, 0.0))
		_glow = GradientTexture2D.new()
		_glow.gradient = g
		_glow.fill = GradientTexture2D.FILL_RADIAL
		_glow.fill_from = Vector2(0.5, 0.5)
		_glow.fill_to = Vector2(1.0, 0.5)
		_glow.width = 256
		_glow.height = 256
		var f := Gradient.new()
		f.set_color(0, Color(0, 0, 0, 0.0))
		f.set_color(1, Color(0, 0, 0, 0.45))
		_fade = GradientTexture2D.new()
		_fade.gradient = f
		_fade.fill_from = Vector2(0, 0.35)
		_fade.fill_to = Vector2(0, 1)
		_fade.width = 8
		_fade.height = 256
		_glow.changed.connect(queue_redraw)
		_fade.changed.connect(queue_redraw)
		resized.connect(queue_redraw)

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), base)
		if image:
			var s := maxf(size.x / image.get_width(), size.y / image.get_height())
			var isz := Vector2(image.get_width(), image.get_height()) * s
			draw_texture_rect(image, Rect2((size - isz) / 2.0, isz), false)
		if _glow:
			var r := maxf(size.x, size.y) * 0.9
			draw_texture_rect(_glow, Rect2(Vector2(size.x * 0.15, -size.y * 0.1) - Vector2(r, r), Vector2(r, r) * 2.0), false)
			draw_texture_rect(_fade, Rect2(Vector2.ZERO, size), false)


## A generated cover: a two-tone gradient from the title's hue, one of four
## patterns (rings, waves, hills, constellation) and the title's initial.
class Cover extends Control:
	var base := Color.GRAY
	var initial := ""
	var pattern := 0
	var pseed := 0
	var _grad: GradientTexture2D

	func _ready() -> void:
		var g := Gradient.new()
		g.set_color(0, base.lightened(0.14))
		g.set_color(1, base.darkened(0.4))
		_grad = GradientTexture2D.new()
		_grad.gradient = g
		_grad.fill_from = Vector2(0.2, 0)
		_grad.fill_to = Vector2(0.5, 1)
		_grad.width = 64
		_grad.height = 64
		_grad.changed.connect(queue_redraw)  # the texture is generated later
		resized.connect(queue_redraw)

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), base)
		if _grad:
			draw_texture_rect(_grad, Rect2(Vector2.ZERO, size), false)
		var ink := Color(1, 1, 1, 0.1)
		var rng := RandomNumberGenerator.new()
		rng.seed = pseed
		match pattern:
			0:  # rings
				var c := Vector2(size.x * rng.randf_range(0.6, 0.85), size.y * rng.randf_range(0.2, 0.6))
				for i in 9:
					draw_arc(c, 14.0 + i * 16.0, 0, TAU, 64, Color(1, 1, 1, 0.13 - i * 0.012), 2.0, true)
				draw_circle(c, 9.0, Color(1, 1, 1, 0.25))
			1:  # waves
				for k in 6:
					var pts := PackedVector2Array()
					var y0 := size.y * (0.35 + k * 0.11)
					var amp := 6.0 + k * 2.0
					var ph := rng.randf() * TAU
					for x in range(0, int(size.x) + 8, 8):
						pts.append(Vector2(x, y0 + sin(x * 0.03 + ph) * amp))
					draw_polyline(pts, Color(1, 1, 1, 0.08 + k * 0.02), 2.0, true)
			2:  # hills with a sun
				draw_circle(Vector2(size.x * rng.randf_range(0.55, 0.85), size.y * 0.32), size.y * 0.13, Color(1, 1, 1, 0.22))
				for k in 3:
					var pts := PackedVector2Array([Vector2(0, size.y)])
					var y0 := size.y * (0.55 + k * 0.13)
					var ph := rng.randf() * TAU
					for x in range(0, int(size.x) + 12, 12):
						pts.append(Vector2(x, y0 + sin(x * (0.012 + k * 0.004) + ph) * (14.0 - k * 3.0)))
					pts.append(Vector2(size.x, size.y))
					draw_colored_polygon(pts, Color(0, 0, 0, 0.12 + k * 0.08))
			_:  # constellation
				var stars := []
				for i in 9:
					stars.append(Vector2(rng.randf_range(0.08, 0.92) * size.x, rng.randf_range(0.1, 0.75) * size.y))
				for i in stars.size() - 1:
					if rng.randf() < 0.7:
						draw_line(stars[i], stars[i + 1], Color(1, 1, 1, 0.12), 1.5, true)
				for p in stars:
					draw_circle(p, rng.randf_range(1.5, 3.5), Color(1, 1, 1, 0.5))
		var font := get_theme_default_font()
		if font and initial != "":
			var px := int(size.y * 0.55)
			var ts := font.get_string_size(initial, HORIZONTAL_ALIGNMENT_LEFT, -1, px)
			draw_string(font, Vector2(size.x - ts.x - size.y * 0.1, size.y * 0.92), initial,
				HORIZONTAL_ALIGNMENT_LEFT, -1, px, ink)


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	# the library itself must not catch clicks: the story player opened on top
	# of it reads them in _unhandled_input (cards are buttons and get theirs)
	mouse_filter = MOUSE_FILTER_IGNORE
	_configure_window()
	_backdrop = Backdrop.new()
	_backdrop.base = background_color
	_backdrop.accent = accent_color
	_backdrop.image = background_image
	_backdrop.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_backdrop.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_backdrop)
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
		_queue_layout())
	refresh()


## Scans stories_folder again and rebuilds the shelf.
func refresh() -> void:
	entries = scan(stories_folder)
	_list_mode = size.x > 0.0 and size.x < list_breakpoint
	_rebuild()


func _rebuild() -> void:
	for c in _grid.get_children():
		c.queue_free()
	for c in _hero_slot.get_children():
		c.queue_free()
	_cards.clear()
	var n := entries.size()
	_heading.text = library_title if library_title != "" else _t("Library")
	_sub.text = subtitle if subtitle != "" else (_t("1 interactive story") if n == 1 else _t("%d interactive stories") % n)
	if n == 0:
		_section.hide()
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 6)
		var l := _label(_t("No stories found in %s") % stories_folder, 20)
		var h := _label(_t("Add story files (.json) to this folder."), 16)
		h.modulate.a = 0.6
		box.add_child(l)
		box.add_child(h)
		_grid.add_child(box)
		return
	var resume := TramaPlayer.last_played()
	var hero: Control = null
	for e in entries:
		if e["path"] == resume:
			hero = _hero(e)
			_hero_slot.add_child(hero)
	_section.visible = hero != null
	for e in entries:
		var card := _card(e)
		_grid.add_child(card)
		_cards.append(card)
	_queue_layout()
	# focus: the card of the story just closed, else Resume, else the first
	var target: Control = hero if hero else _cards[0]
	for c in _cards:
		if c.get_meta("path") == _last_opened:
			target = c
	target.grab_focus.call_deferred()
	if _last_opened == "" or target == hero:
		get_tree().create_timer(0.05).timeout.connect(func(): _scroll.scroll_vertical = 0)
	if animations:
		var all: Array = ([hero] if hero else []) + _cards
		for i in all.size():
			var c: Control = all[i]
			c.modulate.a = 0.0
			var tw := create_tween()
			tw.tween_interval(0.04 * i)
			tw.tween_property(c, "modulate:a", 1.0, 0.35).set_trans(Tween.TRANS_SINE)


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
	var key := s.path + "#" + s.uid + "#" + str(s.nodes.size())
	if _cache.has(key):
		var c: Dictionary = _cache[key].duplicate()
		c["title"] = s.get_title()
		c["description"] = s.description
		c["cover"] = s.cover
		return c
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
	var out := {"path": s.path, "title": s.get_title(), "description": s.description, "locale": s.locale,
		"cover": s.cover, "endings": endings, "words": words, "minutes": maxi(1, int(round(words / 180.0)))}
	_cache[key] = out.duplicate()
	return out


## Opens a story in a player. resume: continue the saved game directly.
func open_story(path: String, resume := false) -> void:
	if _player:
		return
	_last_opened = path
	_player = player_scene.instantiate() if player_scene else TramaPlayer.new()
	_player.story_path = path
	_player.exit_button = true
	_player.resume_on_open = resume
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
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_scroll.scroll_deadzone = 8
	_shelf.add_child(_scroll)
	var pad := MarginContainer.new()
	pad.size_flags_horizontal = SIZE_EXPAND_FILL
	pad.mouse_filter = MOUSE_FILTER_PASS
	pad.name = "Pad"
	_scroll.add_child(pad)
	_page = VBoxContainer.new()
	_page.size_flags_horizontal = SIZE_EXPAND_FILL
	_page.add_theme_constant_override("separation", 14)
	_page.mouse_filter = MOUSE_FILTER_PASS
	pad.add_child(_page)

	var head := HBoxContainer.new()
	head.mouse_filter = MOUSE_FILTER_PASS
	_page.add_child(head)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation", 2)
	titles.mouse_filter = MOUSE_FILTER_PASS
	head.add_child(titles)
	_heading = _label("", 44)
	_heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	titles.add_child(_heading)
	_sub = _label("", 17)
	_sub.modulate.a = 0.6
	titles.add_child(_sub)
	if not (OS.has_feature("web") or OS.has_feature("mobile")):
		_quit = Button.new()
		_quit.text = _t("Quit")
		_quit.flat = true
		_quit.size_flags_vertical = SIZE_SHRINK_BEGIN
		_quit.pressed.connect(func(): get_tree().quit())
		head.add_child(_quit)
	_hero_slot = VBoxContainer.new()
	_hero_slot.mouse_filter = MOUSE_FILTER_PASS
	_page.add_child(_hero_slot)
	_section = _label(_t("All stories").to_upper(), 13)
	_section.modulate.a = 0.55
	_page.add_child(_section)
	_grid = GridContainer.new()
	_grid.size_flags_horizontal = SIZE_EXPAND_FILL
	_grid.mouse_filter = MOUSE_FILTER_PASS
	_page.add_child(_grid)


## The Theme in use that defines the "LibraryCard" type (or null).
func _card_theme() -> Theme:
	var node: Control = self
	while node:
		if node.theme and node.theme.has_stylebox("normal", CARD_TYPE):
			return node.theme
		node = node.get_parent() as Control
	var pt := ThemeDB.get_project_theme()
	return pt if pt != null and pt.has_stylebox("normal", CARD_TYPE) else null


## A clickable surface that still lets drags scroll the shelf (touch).
func _surface(path: String, resume: bool) -> Button:
	var b := Button.new()
	b.set_meta("path", path)
	b.focus_mode = FOCUS_ALL
	b.mouse_filter = MOUSE_FILTER_PASS  # drags reach the ScrollContainer
	b.theme_type_variation = CARD_TYPE
	b.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	var ct := _card_theme()
	if ct:
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			if ct.has_stylebox(st, CARD_TYPE):
				b.add_theme_stylebox_override(st, ct.get_stylebox(st, CARD_TYPE))
	else:
		# the card is opaque (the colour over the background) so its rounded
		# shape can clip the cover: clip_children masks with the card's alpha
		b.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
		var fill := Color(background_color.lerp(Color(card_color, 1.0), card_color.a), 1.0)
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = fill if st != "hover" else fill.lerp(Color(card_color, 1.0), 0.05)
			sb.set_corner_radius_all(14)
			sb.corner_detail = 6
			sb.anti_aliasing = true
			if st in ["normal", "hover"]:
				sb.shadow_color = Color(0, 0, 0, 0.28 if st == "normal" else 0.4)
				sb.shadow_size = 10 if st == "normal" else 18
				sb.shadow_offset = Vector2(0, 4)
			if st == "focus":
				sb.draw_center = false
				sb.border_color = accent_color
				sb.set_border_width_all(2)
				sb.set_expand_margin_all(3)
			b.add_theme_stylebox_override(st, sb)
	b.button_down.connect(func(): _press_scroll = _scroll.scroll_vertical)
	b.pressed.connect(func():
		# a drag that scrolled the shelf is not a tap
		if absi(_scroll.scroll_vertical - _press_scroll) > 6:
			return
		open_story(path, resume))
	if animations:
		var grow := func(on: bool):
			b.pivot_offset = b.size / 2.0
			b.z_index = 1 if on else 0
			create_tween().tween_property(b, "scale", Vector2.ONE * (1.02 if on else 1.0), 0.15).set_trans(Tween.TRANS_SINE)
		b.mouse_entered.connect(grow.bind(true))
		b.mouse_exited.connect(func(): grow.call(b.has_focus()))
		b.focus_entered.connect(grow.bind(true))
		b.focus_exited.connect(grow.bind(false))
	return b


func _cover(e: Dictionary) -> Control:
	var tex: Texture2D = null
	if str(e["cover"]) != "" and ResourceLoader.exists(e["cover"]):
		tex = load(e["cover"]) as Texture2D
	if tex:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.mouse_filter = MOUSE_FILTER_IGNORE
		tr.clip_contents = true
		return tr
	var c := Cover.new()
	c.mouse_filter = MOUSE_FILTER_IGNORE
	var h := absi(hash(str(e["title"])))
	c.base = Color.from_hsv(float(h % 360) / 360.0, cover_saturation, cover_value)
	c.pattern = (h / 360) % 4
	c.pseed = h
	c.initial = str(e["title"]).strip_edges().left(1).to_upper()
	return c


func _progress(e: Dictionary) -> Array:
	var found := 0
	for id in TramaPlayer.endings_found(e["path"]):
		if e["endings"].has(id):
			found += 1
	return [found, e["endings"].size()]


func _badge_text(e: Dictionary) -> String:
	var pr := _progress(e)
	if TramaPlayer.has_save(e["path"]):
		return _t("In progress")
	if pr[1] > 0 and pr[0] == pr[1]:
		return _t("Completed")
	if pr[0] == 0:
		return _t("New")
	return ""


func _badge(text: String) -> Label:
	var bl := _label(text, 12)
	var bs := StyleBoxFlat.new()
	bs.bg_color = Color(0, 0, 0, 0.55)
	bs.set_corner_radius_all(20)
	bs.content_margin_left = 10
	bs.content_margin_right = 10
	bs.content_margin_top = 3
	bs.content_margin_bottom = 3
	bl.add_theme_stylebox_override("normal", bs)
	bl.add_theme_color_override("font_color", Color(1, 1, 1, 0.95))
	bl.position = Vector2(10, 10)
	return bl


func _chip(text: String) -> Label:
	var l := _label(text, 13)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.5, 0.5, 0.5, 0.16)
	sb.set_corner_radius_all(20)
	sb.content_margin_left = 9
	sb.content_margin_right = 9
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	l.add_theme_stylebox_override("normal", sb)
	l.modulate.a = 0.85
	return l


func _bar(found: int, total: int) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size.y = 5
	bar.max_value = maxi(total, 1)
	bar.value = found
	bar.mouse_filter = MOUSE_FILTER_IGNORE
	var bg_sb := StyleBoxFlat.new()
	bg_sb.bg_color = Color(0.5, 0.5, 0.5, 0.22)
	bg_sb.set_corner_radius_all(3)
	var fill := StyleBoxFlat.new()
	fill.bg_color = accent_color
	fill.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("background", bg_sb)
	bar.add_theme_stylebox_override("fill", fill)
	bar.size_flags_horizontal = SIZE_EXPAND_FILL
	bar.size_flags_vertical = SIZE_SHRINK_CENTER
	return bar


func _card(e: Dictionary) -> Button:
	var b := _surface(e["path"], false)
	var pr := _progress(e)
	var box: BoxContainer = HBoxContainer.new() if _list_mode else VBoxContainer.new()
	box.name = "Box"
	box.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	box.add_theme_constant_override("separation", 0)
	box.mouse_filter = MOUSE_FILTER_IGNORE
	b.add_child(box)
	var cover := _cover(e)
	cover.name = "Cover"
	box.add_child(cover)
	var badge := _badge_text(e)
	if badge != "":
		cover.add_child(_badge(badge))

	var inner := MarginContainer.new()
	inner.mouse_filter = MOUSE_FILTER_IGNORE
	inner.size_flags_vertical = SIZE_EXPAND_FILL
	inner.size_flags_horizontal = SIZE_EXPAND_FILL
	var pad := 12 if _list_mode else 16
	for side in ["left", "right", "top", "bottom"]:
		inner.add_theme_constant_override("margin_" + side, pad)
	box.add_child(inner)
	var iv := VBoxContainer.new()
	iv.mouse_filter = MOUSE_FILTER_IGNORE
	iv.add_theme_constant_override("separation", 6)
	inner.add_child(iv)
	var title := _label(e["title"], 19 if _list_mode else 22)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.max_lines_visible = 2
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	iv.add_child(title)
	var chips := HFlowContainer.new()
	chips.mouse_filter = MOUSE_FILTER_IGNORE
	chips.add_theme_constant_override("h_separation", 6)
	chips.add_theme_constant_override("v_separation", 4)
	chips.add_child(_chip(LANGUAGES.get(str(e["locale"]).left(2), str(e["locale"]))))
	if pr[1] > 0:
		chips.add_child(_chip(_t("1 ending") if pr[1] == 1 else _t("%d endings") % pr[1]))
	chips.add_child(_chip(_t("~%d min") % e["minutes"]))
	iv.add_child(chips)
	if str(e["description"]) != "":
		var d := _label(e["description"], 14 if _list_mode else 15)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.max_lines_visible = 2 if _list_mode else 3
		d.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		d.modulate.a = 0.75
		d.size_flags_vertical = SIZE_EXPAND_FILL
		iv.add_child(d)
	else:
		var sp := Control.new()
		sp.size_flags_vertical = SIZE_EXPAND_FILL
		sp.mouse_filter = MOUSE_FILTER_IGNORE
		iv.add_child(sp)
	if pr[1] > 0:
		var row := HBoxContainer.new()
		row.mouse_filter = MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 10)
		row.add_child(_bar(pr[0], pr[1]))
		var pl := _label(_t("%d / %d endings") % [pr[0], pr[1]], 12)
		pl.modulate.a = 0.6
		row.add_child(pl)
		iv.add_child(row)
	return b


## The "Continue reading" banner for the last story in progress.
func _hero(e: Dictionary) -> Button:
	var b := _surface(e["path"], true)
	b.name = "Resume"
	var cover := _cover(e)
	cover.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	b.add_child(cover)
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 0.78))
	g.set_color(1, Color(0, 0, 0, 0.05))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(1, 0)
	gt.width = 256
	gt.height = 4
	var shade := TextureRect.new()
	shade.texture = gt
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	shade.mouse_filter = MOUSE_FILTER_IGNORE
	b.add_child(shade)
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	m.mouse_filter = MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 20)
	b.add_child(m)
	var v := VBoxContainer.new()
	v.mouse_filter = MOUSE_FILTER_IGNORE
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 6)
	m.add_child(v)
	var k := _label(_t("CONTINUE READING"), 12)
	k.add_theme_color_override("font_color", accent_color)
	v.add_child(k)
	var t := _label(e["title"], 30)
	t.add_theme_color_override("font_color", Color.WHITE)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.max_lines_visible = 2
	v.add_child(t)
	var pr := _progress(e)
	if pr[1] > 0:
		var p := _label(_t("%d / %d endings") % [pr[0], pr[1]], 13)
		p.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
		v.add_child(p)
	var pill := _label("▶  " + _t("Resume"), 15)
	var ps := StyleBoxFlat.new()
	ps.bg_color = accent_color
	ps.set_corner_radius_all(20)
	ps.content_margin_left = 16
	ps.content_margin_right = 16
	ps.content_margin_top = 6
	ps.content_margin_bottom = 6
	pill.add_theme_stylebox_override("normal", ps)
	pill.add_theme_color_override("font_color", Color(0.08, 0.07, 0.05) if accent_color.get_luminance() > 0.5 else Color.WHITE)
	pill.size_flags_horizontal = SIZE_SHRINK_BEGIN
	v.add_child(pill)
	return b


func _queue_layout() -> void:
	if not _layout_queued:
		_layout_queued = true
		_layout.call_deferred()


func _layout() -> void:
	_layout_queued = false
	if _grid == null or size.x <= 0.0:
		return
	var w := size.x
	var list := w < list_breakpoint
	if list != _list_mode and not entries.is_empty():
		_list_mode = list
		_rebuild()
		return
	var ins := _safe_insets()
	var m := clampf(w * 0.05, 16.0, 64.0)
	_shelf.add_theme_constant_override("margin_left", int(ins.x))
	_shelf.add_theme_constant_override("margin_right", int(ins.y))
	_shelf.add_theme_constant_override("margin_top", int(ins.z))
	_shelf.add_theme_constant_override("margin_bottom", int(ins.w))
	var pad: MarginContainer = _scroll.get_node("Pad")
	pad.add_theme_constant_override("margin_left", int(m))
	pad.add_theme_constant_override("margin_right", int(m))
	pad.add_theme_constant_override("margin_top", int(clampf(w * 0.04, 20.0, 48.0)))
	pad.add_theme_constant_override("margin_bottom", 32)
	_heading.add_theme_font_size_override("font_size", 30 if list else 42)
	var gap := 14.0 if list else 20.0
	_grid.add_theme_constant_override("h_separation", int(gap))
	_grid.add_theme_constant_override("v_separation", int(gap))
	var avail := w - ins.x - ins.y - 2.0 * m - 10.0
	var cols := 1 if list else clampi(int((avail + gap) / (290.0 + gap)), 1, max_columns)
	_grid.columns = cols
	var cw := floorf((avail - gap * (cols - 1)) / cols)
	for c in _cards:
		var cover: Control = c.get_node("Box/Cover")
		if list:
			c.custom_minimum_size = Vector2(cw, 152)
			cover.custom_minimum_size = Vector2(118, 152)
		else:
			var ch := clampf(cw * 0.5, 130.0, 190.0)
			cover.custom_minimum_size = Vector2(0, ch)
			c.custom_minimum_size = Vector2(cw, ch + 196.0)
	for h in _hero_slot.get_children():
		h.custom_minimum_size = Vector2(avail, 150.0 if list else 190.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_queue_layout()


## Screen-edge insets (notches, rounded corners, home bar) in canvas units:
## left, right, top, bottom.
func _safe_insets() -> Vector4:
	if not OS.has_feature("mobile"):
		return Vector4.ZERO
	var win := get_window()
	var safe := DisplayServer.get_display_safe_area()
	var full := Rect2i(win.position, win.size)
	if safe.size.x <= 0 or full.size.x <= 0:
		return Vector4.ZERO
	var k := size.x / float(full.size.x)
	return Vector4(maxf(0, safe.position.x - full.position.x) * k,
		maxf(0, full.end.x - safe.end.x) * k,
		maxf(0, safe.position.y - full.position.y) * k,
		maxf(0, full.end.y - safe.end.y) * k)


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

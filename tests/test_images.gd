extends "res://tests/trama_test.gd"
## Pictures: bg.image / @bg, portraits / @show / @hide, in the runner, the
## text format, validation, the background, the player and the previews.

const DIR := "user://trama_tests/img"


func _png(name: String, w := 60, h := 100, color := Color.ORANGE) -> String:
	DirAccess.make_dir_recursive_absolute(DIR)
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(color)
	var path := DIR + "/" + name + ".png"
	img.save_png(path)
	return path


func _story() -> TramaStory:
	var anna := _png("anna")
	var sad := _png("anna_sad", 60, 100, Color.BLUE)
	var ben := _png("ben", 80, 100, Color.GREEN)
	var street := _png("street", 320, 180, Color.DARK_SLATE_GRAY)
	return story("""var n: int = 0
char Anna = "Anna" #ff8080
char Ben = "Ben" #80ff80
portrait Anna = %s
portrait Anna sad = %s
portrait Ben = %s

=== start | start
-> s

=== s | scene | mood: calm
@bg %s
@show Anna left
Anna: Hello.
@show Ben right
@show Anna sad
Ben: Hi.
@hide Anna
Ben: Bye.
-> e

=== e | end | "E"
""" % [anna, sad, ben, street])


func test_text_format() -> void:
	var s := _story()
	var anna := s.get_character("Anna")
	eq(anna.get("portraits", {}).keys().size(), 2, "two portraits imported")
	var a := TramaTextFormat.export_text(s, false, false)
	check(a.contains("portrait Anna = "), "default portrait exported")
	check(a.contains("portrait Anna sad = "), "expression exported")
	eq(TramaTextFormat.export_text(TramaTextFormat.import_text(a)["story"], false, false), a, "round trip")
	eq(s.validate(), [], "valid")


func test_runner_stage() -> void:
	var s := _story()
	var r := TramaRunner.new(s)
	r.translate = false
	var stages := []
	r.stage_changed.connect(func(st): stages.append(st))
	r.start()  # Anna: Hello.
	eq(r.stage, {"Anna": {"expr": "default", "at": "left"}}, "@show with a place")
	eq(r.mood_override.get("bg.image", "").get_file(), "street.png", "@bg sets the picture")
	r.advance()  # Ben: Hi.
	eq(r.stage["Anna"], {"expr": "sad", "at": "left"}, "a new expression keeps the place")
	eq(r.stage["Ben"]["at"], "right", "second character")
	var st := r.get_state()
	r.advance()  # Ben: Bye.
	eq(r.stage.keys(), ["Ben"], "@hide")
	var r2 := TramaRunner.new(s)
	r2.translate = false
	r2.load_state(st)
	eq(r2.stage.size(), 2, "the stage is saved and loaded")


func test_validation() -> void:
	var s := _story()
	var bad := story("""char Anna = "Anna"
portrait Anna = res://nope/anna.png

=== start | start
-> s

=== s | scene
@show Anna angry
@show Nobody
@bg res://nope/street.png
Text.
-> e

=== e | end | "E"
""")
	var all := "\n".join(PackedStringArray(bad.validate().map(func(p): return p["msg"])))
	check(all.contains("no 'angry' portrait"), "unknown expression")
	check(all.contains("'Nobody' isn't a declared character"), "unknown character")
	check(all.contains("Image 'res://nope/street.png' not found"), "missing background picture")
	check(all.contains("res://nope/anna.png"), "missing portrait file")
	eq(s.validate(), [], "the good story stays valid")


func test_background_image() -> void:
	var path := _png("bg", 320, 180)
	var bg := TramaBackground.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(bg)
	bg.size = Vector2(640, 360)
	bg.apply(TramaMoods.get_preset("calm", {"bg.image": path, "bg.image_fit": "contain"})["bg"], true)
	check(bg._img != null and bg._img.texture != null, "picture loaded")
	eq(bg._img.stretch_mode, TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "contain")
	near(bg._img.modulate.a, 1.0, "fully visible")
	bg.apply(TramaMoods.get_preset("calm")["bg"], true)
	near(bg._img.modulate.a, 0.0, "gone when the mood has none")
	bg.queue_free()


func test_player_portraits() -> void:
	TramaSaves.root = "user://trama_tests/"
	var s := _story()
	var path := "user://trama_tests/images_test.json"
	s.save_file(path)
	var p := TramaPlayer.new()
	p.story_path = path
	p.show_title_screen = false
	p.responsive = false
	p.chars_per_second = 0
	p.music_enabled = false
	p.ambience_enabled = false
	p.sfx_enabled = false
	(Engine.get_main_loop() as SceneTree).root.add_child(p)
	p.size = Vector2(1280, 720)
	p._apply_layout()
	for i in 20:
		p._pump()
	eq(p._portraits.keys(), ["Anna"], "portrait shown")
	var t: TextureRect = p._portraits["Anna"]
	check(t.texture != null, "with its picture")
	near(t.position.x + t.size.x * 0.5, 1280 * 0.22, "on the left", 1.0)
	near(t.size.y, 720 * TramaPlayer.PORTRAIT_H, "portrait height", 1.0)
	p._advance()
	for i in 20:
		p._pump()
	eq(p._portraits.size(), 2, "second portrait")
	eq(p._portraits["Anna"].self_modulate, TramaPlayer.DIM, "the one not speaking steps back")
	eq(p._portraits["Ben"].self_modulate, Color.WHITE, "the speaker stays bright")
	p._advance()
	for i in 20:
		p._pump()
	check(not p._portraits.has("Anna"), "@hide removes it")
	p.queue_free()
	TramaSaves.root = "user://"


func test_preview_stage() -> void:
	var s := _story()
	var Screen = load("res://addons/trama/editor/trama_screen_preview.gd")
	var m: Dictionary = Screen.resolve(s)
	eq(m["e"]["stage"].keys(), ["Ben"], "previews follow @show / @hide")
	eq(str(m["e"]["ov"].get("bg.image", "")).get_file(), "street.png", "and @bg")

extends "res://tests/trama_test.gd"
## TramaPlayer end to end (headless): builds its interface, lays out with
## TramaLayout, plays a story, saves and loads. Uses its own save folder.

const STORY := """title: Player test
locale: it
var n: int = 0
char A = "Anna" #ff8080

=== start | start
-> s

=== s | scene | mood: storm | "Titolo {n}"
A: Ciao.
[if n == 0] @set n += 1
Hai {n}.
-> c

=== c | choice | "Allora?"
* Sì [once] -> e
* No -> e

=== e | end | "Fine {n}"
Epilogo {n}.
"""


func _player(path: String) -> TramaPlayer:
	var p := TramaPlayer.new()
	p.story_path = path
	p.show_title_screen = false
	p.responsive = false
	p.chars_per_second = 0
	p.music_enabled = false
	p.ambience_enabled = false
	p.sfx_enabled = false
	(Engine.get_main_loop() as SceneTree).root.add_child(p)
	p.set_deferred("size", Vector2(1280, 720))
	p.size = Vector2(1280, 720)
	p._apply_layout()
	return p


func _drain(p: TramaPlayer) -> void:
	for i in 50:
		p._pump()


func test_play_save_load() -> void:
	TramaSaves.root = "user://trama_tests/"
	var path := "user://trama_tests/player_test.json"
	DirAccess.make_dir_recursive_absolute("user://trama_tests")
	var s := story(STORY, path)
	s.save_file(path)
	var p := _player(path)
	_drain(p)
	eq(p._speaker.text, "Anna", "speaker name shown")
	eq(p._body.text, "Ciao.", "first line")
	p._advance()
	_drain(p)
	eq(p._body.text, "Hai 1.", "conditional @set ran before the line")
	# the layout comes from TramaLayout
	var L := TramaLayout.compute(1280, 720)
	near(p._box.offset_top, -L["box_top"], "box placed by TramaLayout")
	near(p._box.offset_left, L["box_left"], "box margin by TramaLayout")
	# save in a slot, load it back
	p._save_slot(1)
	var slot: Dictionary = TramaSaves.slots(path).get("1", {})
	eq(slot.get("state", {}).get("v"), TramaRunner.STATE_VERSION, "slot saved with the state version")
	p._advance()
	_drain(p)
	eq(p._state, "choice", "choice shown")
	eq(p._choices.get_child_count(), 2, "two options")
	p._load_slot(1)
	_drain(p)
	eq(p._body.text, "Hai 1.", "slot loads the line it was saved on")
	p._advance()
	_drain(p)
	(p._choices.get_child(0) as Button).pressed.emit()
	_drain(p)
	eq(p._state, "end", "ending reached")
	eq(p._end_title.text, "Fine 1", "ending title interpolated")
	check(TramaSaves.endings_found(path).size() == 1, "ending recorded")
	check(not TramaSaves.has_save(path), "autosave cleared at the ending")
	p.queue_free()
	TramaSaves.root = "user://"


func test_atomic_write() -> void:
	TramaSaves.root = "user://trama_tests/"
	TramaSaves.write_json("user://trama_tests/x.json", {"a": 1})
	TramaSaves.write_json("user://trama_tests/x.json", {"a": 2})
	eq(TramaSaves.load_json("user://trama_tests/x.json", {}), {"a": 2.0}, "overwrites through the temporary file")
	check(not FileAccess.file_exists("user://trama_tests/x.json.tmp"), "no temporary file left")
	TramaSaves.root = "user://"

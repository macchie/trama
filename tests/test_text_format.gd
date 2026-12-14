extends "res://tests/trama_test.gd"
## The screenplay text format: import, export, round trips.

const SAMPLE := """title: Test
locale: en
var gold: int = 1
var key: bool = false
char K = "Old Keeper" #ffcc66 blip 60

=== start | start
-> hello

=== hello | scene | mood: calm | "Hello" | chapter: "One"
K: Hi! You have {gold} coin.
> Note: forced narration
@set gold += 1
-> pick

=== pick | choice | "Well?" | timeout: 5 -> 2 | chapter: "One"
* Take the key [if not key] -> take
* Leave -> bye

=== take | set
key = true
-> bye

=== bye | end | "Bye" | mood: dawn | credits: off
The end.

=== credits
# Test
Thanks.
"""


func test_import() -> void:
	var s := story(SAMPLE)
	eq(s.get_title(), "Test", "title")
	eq(s.nodes.size(), 5, "node count")
	eq(s.variables.size(), 2, "variables")
	eq(s.characters[0]["name"], "Old Keeper", "character")
	eq(s.nodes["pick"]["timeout_option"], 1, "timeout option is 0-based")
	eq(s.nodes["pick"]["options"][0]["cond"], "not key", "option condition")
	eq(s.nodes["bye"]["credits"], false, "credits: off")
	eq(s.frames.size(), 1, "chapter frame")
	eq(s.credits, "# Test\nThanks.", "credits block")
	eq(s.validate(), [], "no problems")


func test_round_trip() -> void:
	var s := story(SAMPLE)
	var a := TramaTextFormat.export_text(s)
	var s2: TramaStory = TramaTextFormat.import_text(a)["story"]
	eq(TramaTextFormat.export_text(s2), a, "export → import → export is stable")


func test_round_trip_demo_stories() -> void:
	for p in _stories():
		var s := TramaStory.load_file(p)
		var a := TramaTextFormat.export_text(s)
		var res := TramaTextFormat.import_text(a, s)
		eq(res["errors"], [], p.get_file() + " imports cleanly")
		eq(TramaTextFormat.export_text(res["story"]), a, p.get_file() + " round trip")


func test_warnings() -> void:
	var res := TramaTextFormat.import_text("=== a | sceen\n=== b | scene | wat: 1\n")
	check(res["errors"].size() >= 2, "unknown type and field reported")


func _stories() -> Array:
	var out := []
	for f in DirAccess.get_files_at("res://stories"):
		if f.ends_with(".json"):
			out.append("res://stories/" + f)
	return out

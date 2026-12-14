extends "res://tests/trama_test.gd"
## The editor's screen previews: atmosphere worked out along the graph.

const Screen := preload("res://addons/trama/editor/trama_screen_preview.gd")


func test_resolve_keep_current() -> void:
	var s := story("""=== start | start
-> a

=== a | scene | mood: storm
Line.
-> b

=== b | scene
@mood winter
Line.
-> c

=== c | choice
* x -> e

=== e | end | "E"
""")
	var m := Screen.resolve(s)
	eq(m["b"]["mood"], "storm", "keep current inherits the previous scene")
	eq(m["c"]["mood"], "winter", "@mood inside a scene carries on")
	eq(m["_endings"], ["e"], "endings listed")


func test_resolve_demo_stories() -> void:
	for f in DirAccess.get_files_at("res://stories"):
		if not f.ends_with(".json"):
			continue
		var s := TramaStory.load_file("res://stories/" + f)
		var m := Screen.resolve(s)
		var r := TramaExplorer.new().explore(s)
		for k in r["endings"]:
			check(m.has(k.get_slice(":", k.get_slice_count(":") - 1)), f + ": reachable ending has a preview state " + k)


func test_conditions_in_previews() -> void:
	var s := story("""var x: int = 1

=== start | start
-> hub

=== hub | choice
* Bar [once] -> bar
* Leave [if seen("bar")] -> e

=== bar | scene
[if x == 1] shown
[else] hidden here
[if seen("hub")] @mood storm
Line.
-> hub

=== e | end | "E"
Visited the bar {visits("bar")} time.
""")
	var m := Screen.resolve(s)
	eq(m["e"]["mood"], "storm", "conditional @mood applied when its condition holds (seen)")
	var st := Screen.enter(s.nodes["bar"], m["bar"], s)
	eq(st["visited"][s.path + ":bar"], 1, "the node itself counts as visited")

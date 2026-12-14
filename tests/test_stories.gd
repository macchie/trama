extends "res://tests/trama_test.gd"
## Every story in res://stories: valid, every ending reachable, no softlocks.

func test_stories_validate() -> void:
	for p in _stories():
		var s := TramaStory.load_file(p)
		check(s != null, p + " loads")
		if s:
			eq(s.validate(), [], p.get_file() + " has no problems")


func test_stories_routes() -> void:
	for p in _stories():
		var s := TramaStory.load_file(p)
		var r := TramaExplorer.new().explore(s)
		var name: String = p.get_file()
		check(not r["truncated"], name + " explored completely")
		eq(r["unreachable"], [], name + " every ending reachable")
		eq(r["softlocks"], [], name + " no softlocks")
		eq(r["failures"], [], name + " no runtime failures")
		check(r["endings"].size() > 0, name + " has endings")


func test_moods_resolve() -> void:
	for m in TramaMoods.names():
		var p := TramaMoods.get_preset(m)
		check(p.has("bg") and p.has("music") and p.has("fx"), m + " resolves to a full preset")
		check(TramaMoods.BG_STYLES.has(p["bg"]["style"]), m + " has a known background style")


func _stories() -> Array:
	var out := []
	for f in DirAccess.get_files_at("res://stories"):
		if f.ends_with(".json"):
			out.append("res://stories/" + f)
	return out

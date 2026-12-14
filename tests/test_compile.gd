extends "res://tests/trama_test.gd"
## Every script of the addon compiles (the editor's too, which the other
## tests don't load).


func test_all_scripts_compile() -> void:
	var files := []
	_collect("res://addons/trama", files)
	check(files.size() > 20, "found the addon's scripts")
	for p in files:
		var sc := load(p) as GDScript
		check(sc != null and sc.can_instantiate(), p + " compiles")


func _collect(dir: String, out: Array) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_collect(dir.path_join(d), out)

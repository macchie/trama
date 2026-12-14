extends SceneTree
## Runs every res://tests/test_*.gd (methods named test_*).
##   godot --headless --path . -s res://tests/run_tests.gd [-- name_filter]
## A script or engine error during a test fails it, even when the test stops
## half-way (GDScript errors don't throw).


## Collects the errors printed while a test runs.
class ErrorCatcher extends Logger:
	var errors: Array = []
	var _mutex := Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _backtraces: Array) -> void:
		if error_type == ERROR_TYPE_WARNING:
			return
		_mutex.lock()
		errors.append("%s (%s:%d %s)" % [rationale if rationale != "" else code, file.get_file(), line, function])
		_mutex.unlock()

	func _log_message(_message: String, _error: bool) -> void:
		pass

	func take() -> Array:
		_mutex.lock()
		var e := errors.duplicate()
		errors.clear()
		_mutex.unlock()
		return e


func _initialize() -> void:
	# the scene tree is ready only after the first frame starts: tests that
	# add nodes (the player) need it
	_run.call_deferred()


func _run() -> void:
	var catcher := ErrorCatcher.new()
	OS.add_logger(catcher)
	var filter := ""
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		filter = args[0]
	var files := []
	for f in DirAccess.get_files_at("res://tests"):
		if f.begins_with("test_") and f.ends_with(".gd"):
			files.append("res://tests/" + f)
	files.sort()
	var total_checks := 0
	var total_tests := 0
	var failed := []
	var t0 := Time.get_ticks_msec()
	for path in files:
		var script: GDScript = load(path)
		catcher.take()
		if script == null or not script.can_instantiate():
			failed.append("%s: does not compile" % path)
			continue
		var inst = script.new()
		for m in inst.get_method_list():
			var name: String = m["name"]
			if not name.begins_with("test_"):
				continue
			if filter != "" and not (path + "." + name).contains(filter):
				continue
			total_tests += 1
			inst._current = path.get_file().get_basename() + "." + name
			var before: int = inst.failures.size()
			catcher.take()
			inst.call(name)
			for e in catcher.take():
				inst.failures.append("%s: error: %s" % [inst._current, e])
			print(("  ok    " if inst.failures.size() == before else "  FAIL  ") + inst._current)
		total_checks += inst.checks
		failed.append_array(inst.failures)
	OS.remove_logger(catcher)
	print("")
	for f in failed:
		print("FAIL " + f)
	print("%d tests, %d checks, %d failures (%.1f s)" % [total_tests, total_checks, failed.size(), (Time.get_ticks_msec() - t0) / 1000.0])
	quit(1 if not failed.is_empty() else 0)

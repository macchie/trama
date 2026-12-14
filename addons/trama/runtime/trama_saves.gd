@tool
class_name TramaSaves
extends RefCounted
## Everything TramaPlayer keeps between sessions, in user://: autosaves and
## save slots (per story), endings discovered, lines already read and the
## settings. Files are JSON, written atomically (temporary file + rename), so
## a crash while saving never leaves a broken file behind.
##
## A save's "state" is TramaRunner.get_state(); TramaRunner.load_state()
## reads older versions too.

## Where the files go (tests point it elsewhere so real saves stay safe).
static var root := "user://"
const SAVE_FILE := "trama_save.json"
const SLOTS_FILE := "trama_slots.json"
const ENDINGS_FILE := "trama_endings.json"
const READ_FILE := "trama_read.json"
const SETTINGS_FILE := "trama_settings.json"


# --- autosave (one per story) ----------------------------------------------------

## Autosaves of every story, by story path. Older save files held a single
## story ({"story", "state"}) and are read too.
static func autosaves() -> Dictionary:
	var data = load_json(root + SAVE_FILE, {})
	if not (data is Dictionary):
		return {}
	if data.has("saves") and data["saves"] is Dictionary:
		return data["saves"]
	if data.has("story") and data.get("state") is Dictionary:
		return {data["story"]: data["state"]}
	return {}


static func autosave_times() -> Dictionary:
	var data = load_json(root + SAVE_FILE, {})
	return data.get("times", {}) if data is Dictionary and data.get("times") is Dictionary else {}


static func autosave(path: String):
	return autosaves().get(path)


static func set_autosave(path: String, state: Dictionary) -> void:
	var all := autosaves()
	all[path] = state
	var times := autosave_times()
	times[path] = int(Time.get_unix_time_from_system())
	write_json(root + SAVE_FILE, {"saves": all, "times": times})


static func clear_autosave(path: String) -> void:
	var all := autosaves()
	all.erase(path)
	var times := autosave_times()
	times.erase(path)
	write_json(root + SAVE_FILE, {"saves": all, "times": times})


static func has_save(path: String) -> bool:
	return autosaves().get(path) is Dictionary


## The story with the most recent game in progress ("" if none).
static func last_played() -> String:
	var saves := autosaves()
	var times := autosave_times()
	var best := ""
	var best_t := -1
	for p in saves:
		var t := int(times.get(p, 0))
		if t > best_t:
			best_t = t
			best = p
	return best


# --- save slots -------------------------------------------------------------------

## The slots of a story: {"1": {state, date, label}, …}.
static func slots(path: String) -> Dictionary:
	var all = load_json(root + SLOTS_FILE, {})
	return all.get(path, {}) if all is Dictionary else {}


static func save_slot(path: String, slot: int, state: Dictionary, label: String) -> void:
	var all = load_json(root + SLOTS_FILE, {})
	if not (all is Dictionary):
		all = {}
	var mine: Dictionary = all.get(path, {})
	mine[str(slot)] = {"state": state, "date": Time.get_datetime_string_from_system(false, true).left(16), "label": label}
	all[path] = mine
	write_json(root + SLOTS_FILE, all)


# --- endings, read lines, settings ---------------------------------------------------

## Ids ("file:node") of the endings reached in the story at this path.
static func endings_found(path: String) -> Array:
	var data = load_json(root + ENDINGS_FILE, {})
	return data.get(path, []) if data is Dictionary else []


static func record_ending(path: String, id: String) -> void:
	var data = load_json(root + ENDINGS_FILE, {})
	if not (data is Dictionary):
		data = {}
	var list: Array = data.get(path, [])
	if id != "" and not list.has(id):
		list.append(id)
	data[path] = list
	write_json(root + ENDINGS_FILE, data)


## Keys of the lines already read (for Skip), across stories.
static func read_lines() -> Dictionary:
	var d = load_json(root + READ_FILE, {})
	return d if d is Dictionary else {}


static func save_read_lines(read: Dictionary) -> void:
	write_json(root + READ_FILE, read)


## The settings, over `defaults` (keys the file lacks keep the default).
static func load_settings(defaults: Dictionary) -> Dictionary:
	var s := defaults.duplicate()
	var saved = load_json(root + SETTINGS_FILE, {})
	if saved is Dictionary:
		s.merge(saved, true)
	return s


static func save_settings(settings: Dictionary) -> void:
	write_json(root + SETTINGS_FILE, settings)


# --- files -------------------------------------------------------------------------

static func load_json(path: String, fallback):
	if not FileAccess.file_exists(path):
		return fallback
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	return d if d != null else fallback


## Writes the whole file or nothing: a temporary file, then a rename.
static func write_json(path: String, data) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("Trama: can't write %s (%s)" % [path, error_string(FileAccess.get_open_error())])
		return
	f.store_string(JSON.stringify(data))
	f.close()
	var err := DirAccess.rename_absolute(tmp, path)
	if err != OK:
		# some platforms can't rename over an existing file
		DirAccess.remove_absolute(path)
		err = DirAccess.rename_absolute(tmp, path)
		if err != OK:
			push_warning("Trama: can't save %s (%s)" % [path, error_string(err)])

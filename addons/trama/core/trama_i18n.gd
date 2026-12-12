@tool
class_name TramaI18n
extends RefCounted
## Translation export: writes one Godot translation CSV with every
## player-visible string of a story and the chapter files it reaches.
## Keys are stable (story uid + line/option id), so re-exporting after edits
## keeps existing translations; rows whose source text changed are marked
## in the "_status" column (Godot ignores columns starting with "_").

const STATUS_COL := "_status"


## Returns [[key, source_text], ...] for a story file.
static func entries(s: TramaStory) -> Array:
	var out := []
	var ids := s.nodes.keys()
	ids.sort()
	for id in ids:
		var d: Dictionary = s.nodes[id]
		match d["type"]:
			"start":
				_add(out, s.key_for(id + ".title"), d.get("title", ""))
			"scene":
				_add(out, s.key_for(id + ".title"), d.get("title", ""))
				for l in d["lines"]:
					if TramaStory.is_text_line(l["text"]):
						_add(out, s.key_for(l["id"]), l["text"].strip_edges())
			"choice":
				_add(out, s.key_for(id + ".prompt"), d.get("prompt", ""))
				for o in d["options"]:
					_add(out, s.key_for(o.get("id", "")), o.get("text", ""))
			"end":
				_add(out, s.key_for(id + ".title"), d.get("title", ""))
				_add(out, s.key_for(id + ".text"), d.get("text", ""))
	return out


static func _add(out: Array, key: String, text) -> void:
	if str(text).strip_edges() != "":
		out.append([key, str(text)])


## Writes/merges the CSV. Returns {path, rows, new, changed, locales}.
static func export_csv(stories: Array, csv_path: String, locales: PackedStringArray) -> Dictionary:
	var source_locale: String = stories[0].locale if not stories.is_empty() else "en"
	var old := _read_csv(csv_path)
	var all_locales := PackedStringArray()
	for l in old["locales"]:
		if l != source_locale and not all_locales.has(l):
			all_locales.append(l)
	for l in locales:
		l = l.strip_edges()
		if l != "" and l != source_locale and not all_locales.has(l):
			all_locales.append(l)
	var f := FileAccess.open(csv_path, FileAccess.WRITE)
	if f == null:
		return {"error": "Can't write %s" % csv_path}
	var header := PackedStringArray(["keys", source_locale])
	header.append_array(all_locales)
	header.append(STATUS_COL)
	f.store_csv_line(header)
	var counts := {"new": 0, "changed": 0, "rows": 0}
	for s in stories:
		for e in entries(s):
			var row := PackedStringArray([e[0], e[1]])
			var prev: Dictionary = old["rows"].get(e[0], {})
			var status := ""
			if prev.is_empty():
				status = "new"
				counts["new"] += 1
			elif prev.get(old["source"], e[1]) != e[1]:
				status = "changed"
				counts["changed"] += 1
			elif prev.get(STATUS_COL, "") == "changed":
				status = "changed"  # still waiting for a translator
			for l in all_locales:
				row.append(prev.get(l, ""))
			row.append(status)
			f.store_csv_line(row)
			counts["rows"] += 1
	f.close()
	counts["path"] = csv_path
	counts["locales"] = all_locales
	return counts


static func _read_csv(path: String) -> Dictionary:
	var res := {"locales": PackedStringArray(), "rows": {}, "source": ""}
	if not FileAccess.file_exists(path):
		return res
	var f := FileAccess.open(path, FileAccess.READ)
	var header := f.get_csv_line()
	if header.size() < 2:
		return res
	res["source"] = header[1]
	for i in range(1, header.size()):
		if not header[i].begins_with("_"):
			res["locales"].append(header[i])
	while not f.eof_reached():
		var row := f.get_csv_line()
		if row.size() < 2 or row[0] == "":
			continue
		var d := {}
		for i in range(1, min(row.size(), header.size())):
			d[header[i]] = row[i]
		res["rows"][row[0]] = d
	return res


## Adds the .translation files Godot generates from the CSV to the project.
static func register(csv_path: String, locales: PackedStringArray, source_locale: String) -> void:
	var key := "internationalization/locale/translations"
	var list: PackedStringArray = ProjectSettings.get_setting(key, PackedStringArray())
	var base := csv_path.get_basename()
	var all := PackedStringArray([source_locale])
	all.append_array(locales)
	for l in all:
		var p := "%s.%s.translation" % [base, l]
		if not list.has(p):
			list.append(p)
	ProjectSettings.set_setting(key, list)
	ProjectSettings.save()

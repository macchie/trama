@tool
class_name TramaSfx
extends Node
## Plays one-shot sounds: built-in sounds from TramaSoundLibrary (by name),
## project sounds (names registered in the Sounds tab) and audio files
## (res:// paths). Also makes the typing blips.

const POOL := 8

var editor_preview := false
var _players: Array[AudioStreamPlayer] = []
var _blips: Dictionary = {}
var _files: Dictionary = {}
var _next := 0


func _ready() -> void:
	TramaAudio.ensure_buses()
	for i in POOL:
		var p := AudioStreamPlayer.new()
		p.bus = TramaAudio.BUS_SFX
		add_child(p)
		_players.append(p)


## Routes sound effects through the FX bus (so mood audio effects apply).
func set_through_fx(on: bool) -> void:
	var idx := AudioServer.get_bus_index(TramaAudio.BUS_SFX)
	if idx != -1:
		AudioServer.set_bus_send(idx, TramaAudio.BUS_FX if on else "Master")


## name: built-in sound, project sound name, or res:// path.
func play(name: String, volume := 1.0, pitch := 1.0) -> bool:
	var s := get_stream(name)
	if s == null:
		push_warning("Trama: unknown sound '%s'" % name)
		return false
	var p := _players[_next]
	_next = (_next + 1) % POOL
	p.stream = s
	p.volume_db = linear_to_db(max(volume, 0.0001))
	p.pitch_scale = clampf(pitch, 0.25, 4.0)
	p.play()
	return true


func get_stream(name: String) -> AudioStream:
	var path := TramaMoods.resolve_audio(name)
	if path != "":
		if not _files.has(path):
			_files[path] = load(path) if ResourceLoader.exists(path) else null
		return _files[path]
	return TramaSoundLibrary.get_stream(name)


## Renders sounds ahead of time so the first play doesn't stutter.
func prewarm(names: Array) -> void:
	for n in names:
		get_stream(n)


## Short typing blip; pitch is a MIDI note (60 = middle C).
func blip(note: int, volume := 0.5) -> void:
	if not _blips.has(note):
		var f := TramaAudio.midi_freq(note)
		# a short, soft "tick": sine + a little third harmonic, a quick
		# pitch drop and a fast attack/decay (no harsh square edges)
		_blips[note] = TramaAudio.render_wav(0.06, func(t):
			var env: float = minf(t / 0.002, 1.0) * exp(-t * 70.0)
			var ph: float = f * (t - 0.04 * t * t / 0.06)
			return (sin(TAU * ph) + 0.25 * sin(TAU * ph * 3.0) * exp(-t * 120.0)) * 0.3 * env)
	var p := _players[_next]
	_next = (_next + 1) % POOL
	p.stream = _blips[note]
	p.volume_db = linear_to_db(max(volume, 0.0001))
	p.pitch_scale = randf_range(0.97, 1.03)
	p.play()

@tool
class_name TramaAudioDirector
extends Node
## Plays a mood's whole soundscape from a preset (TramaMoods.get_preset):
##   music      procedural music (TramaMusic)
##   track      background music file, crossfaded; a scene that uses the
##              same file as the previous one keeps it playing seamlessly
##   ambience   two procedural ambience layers (TramaAmbience)
##   fx         effect chain on the "Trama FX" bus, glided between values
## plus sound effects (TramaSfx). Used by the game player and by every
## editor preview, so what you hear in the editor is what players hear.

const DEFAULT_FADE := 1.5

## Run inside the editor (previews). Set before adding to the tree.
var editor_preview := false:
	set(v):
		editor_preview = v
		for n in [music, ambience, ambience2, sfx]:
			if n:
				n.editor_preview = v
var music_enabled := true
var ambience_enabled := true

var music: TramaMusic
var ambience: TramaAmbience
var ambience2: TramaAmbience
var sfx: TramaSfx

var _tracks: Array[AudioStreamPlayer] = []
var _active := 0
var _track_file := ""
var _fx_cur := {}
var _fx_from := {}
var _fx_to := {}
var _fx_t := 1.0
var _fx_dur := 0.0


func _ready() -> void:
	TramaAudio.ensure_buses()
	music = TramaMusic.new()
	ambience = TramaAmbience.new()
	ambience2 = TramaAmbience.new()
	sfx = TramaSfx.new()
	for n in [music, ambience, ambience2, sfx]:
		n.editor_preview = editor_preview
		add_child(n)
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.bus = TramaAudio.BUS_TRACK
		p.playback_type = AudioServer.PLAYBACK_TYPE_STREAM  # web: keep bus effects
		p.volume_db = -80.0
		add_child(p)
		_tracks.append(p)
	for key in TramaMoods.SCHEMA:
		if key.begins_with("fx.") and key != "fx.sfx":
			_fx_cur[key.substr(3)] = float(TramaMoods.SCHEMA[key]["default"])
	_push_fx(_fx_cur)


## Applies a full preset. fade: seconds for the transition (< 0 = default).
func apply(p: Dictionary, fade := -1.0, instant := false) -> void:
	var secs := 0.0 if instant else (DEFAULT_FADE if fade < 0.0 else fade)
	music.set_params(p.get("music", {}), instant)
	if music_enabled:
		music.start()
	ambience.set_params(p.get("ambience", {}), instant)
	ambience2.set_params(p.get("ambience2", {}), instant)
	if ambience_enabled:
		ambience.start()
		ambience2.start()
	_apply_track(p.get("track", {}), instant)
	_apply_fx(p.get("fx", {}), secs)
	sfx.set_through_fx(p.get("fx", {}).get("sfx", false))


func play_sfx(name: String, volume := 1.0, pitch := 1.0) -> bool:
	return sfx.play(name, volume, pitch)


func stop_all() -> void:
	music.stop_music()
	ambience.stop()
	ambience2.stop()
	for p in _tracks:
		p.stop()
	_track_file = ""


## Sets the player-facing volumes (0..1) of music (procedural + track),
## ambience and sound effects.
static func set_volumes(music_vol: float, ambience_vol: float, sfx_vol: float) -> void:
	TramaAudio.ensure_buses()
	TramaAudio.set_bus_volume(TramaAudio.BUS_MUSIC, music_vol)
	TramaAudio.set_bus_volume(TramaAudio.BUS_TRACK, music_vol)
	TramaAudio.set_bus_volume(TramaAudio.BUS_AMBIENCE, ambience_vol)
	TramaAudio.set_bus_volume(TramaAudio.BUS_SFX, sfx_vol)


## The file currently playing as background track ("" = none).
func current_track() -> String:
	return _track_file


# --- background track ---------------------------------------------------------------

func _apply_track(t: Dictionary, instant: bool) -> void:
	var file := TramaMoods.resolve_audio(str(t.get("file", "")))
	var vol := float(t.get("volume", 0.8))
	var cur := _tracks[_active]
	if file == _track_file:
		if file != "":
			_fade_player(cur, vol, 0.0 if instant else 1.0, false)
		return
	if _track_file != "":
		_fade_player(cur, 0.0, 0.0 if instant else float(t.get("fade_out", 2.0)), true)
	_track_file = ""
	if file == "":
		return
	var stream: AudioStream = load(file) if ResourceLoader.exists(file) else null
	if stream == null:
		push_warning("Trama: background track not found: " + file)
		return
	_track_file = file
	_set_loop(stream, bool(t.get("loop", true)))
	_active = 1 - _active
	var nxt := _tracks[_active]
	nxt.stream = stream
	nxt.volume_db = linear_to_db(vol) if instant else -80.0
	nxt.play(float(t.get("start", 0.0)))
	_fade_player(nxt, vol, 0.0 if instant else float(t.get("fade_in", 2.0)), false)


func _fade_player(p: AudioStreamPlayer, target: float, secs: float, stop_after: bool) -> void:
	var tw: Tween = p.get_meta("tween") if p.has_meta("tween") else null
	if tw and tw.is_valid():
		tw.kill()
	if secs <= 0.0:
		p.volume_db = linear_to_db(maxf(target, 0.0001))
		if stop_after:
			p.stop()
		return
	tw = create_tween()
	p.set_meta("tween", tw)
	var from := db_to_linear(p.volume_db)
	tw.tween_method(func(x): p.volume_db = linear_to_db(maxf(x, 0.0001)), from, target, secs)
	if stop_after:
		tw.tween_callback(p.stop)


static func _set_loop(stream: AudioStream, loop: bool) -> void:
	if stream is AudioStreamOggVorbis or stream is AudioStreamMP3:
		stream.loop = loop
	elif stream is AudioStreamWAV and stream.loop_end > 0:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD if loop else AudioStreamWAV.LOOP_DISABLED


# --- audio effects ----------------------------------------------------------------------

func _apply_fx(fx: Dictionary, secs: float) -> void:
	_fx_from = _fx_cur.duplicate()
	_fx_to = {}
	for k in _fx_cur:
		_fx_to[k] = float(fx.get(k, _fx_cur[k]))
	if secs <= 0.0:
		_fx_cur = _fx_to.duplicate()
		_fx_t = 1.0
		_push_fx(_fx_cur)
	else:
		_fx_dur = secs
		_fx_t = 0.0


func _process(delta: float) -> void:
	if Engine.is_editor_hint() and not editor_preview:
		return
	if _fx_t < 1.0:
		_fx_t = minf(1.0, _fx_t + delta / maxf(_fx_dur, 0.001))
		var w := smoothstep(0.0, 1.0, _fx_t)
		for k in _fx_to:
			_fx_cur[k] = lerpf(_fx_from.get(k, _fx_to[k]), _fx_to[k], w)
		_push_fx(_fx_cur)


func _push_fx(v: Dictionary) -> void:
	var hp := TramaAudio.fx_effect("highpass") as AudioEffectHighPassFilter
	if hp:
		hp.cutoff_hz = v["highpass"]
		TramaAudio.fx_set_enabled("highpass", v["highpass"] > 25.0)
	var lp := TramaAudio.fx_effect("lowpass") as AudioEffectLowPassFilter
	if lp:
		lp.cutoff_hz = v["lowpass"]
		TramaAudio.fx_set_enabled("lowpass", v["lowpass"] < 19500.0)
	var dist := TramaAudio.fx_effect("distortion") as AudioEffectDistortion
	if dist:
		dist.drive = clampf(v["distortion"] * 0.9, 0.0, 0.95)
		dist.post_gain = -14.0 * v["distortion"]
		TramaAudio.fx_set_enabled("distortion", v["distortion"] > 0.01)
	var ch := TramaAudio.fx_effect("chorus") as AudioEffectChorus
	if ch:
		ch.wet = v["chorus"]
		ch.dry = 1.0
		TramaAudio.fx_set_enabled("chorus", v["chorus"] > 0.01)
	var ph := TramaAudio.fx_effect("phaser") as AudioEffectPhaser
	if ph:
		ph.depth = 0.2 + v["phaser"] * 3.8
		ph.feedback = 0.3 + 0.4 * v["phaser"]
		ph.rate_hz = 0.4
		TramaAudio.fx_set_enabled("phaser", v["phaser"] > 0.01)
	var dl := TramaAudio.fx_effect("echo") as AudioEffectDelay
	if dl:
		var ms: float = v["echo_time"] * 1000.0
		dl.tap1_active = true
		dl.tap1_delay_ms = ms
		dl.tap1_level_db = linear_to_db(maxf(v["echo"], 0.0001))
		dl.feedback_delay_ms = ms
		dl.feedback_level_db = linear_to_db(maxf(v["echo"] * v["echo_feedback"], 0.0001))
		dl.dry = 1.0
		TramaAudio.fx_set_enabled("echo", v["echo"] > 0.01)
	var rv := TramaAudio.fx_effect("reverb") as AudioEffectReverb
	if rv:
		rv.wet = v["reverb"]
		rv.room_size = v["room"]
		rv.dry = 1.0 - v["reverb"] * 0.4
		TramaAudio.fx_set_enabled("reverb", v["reverb"] > 0.01)
	var pt := TramaAudio.fx_effect("pitch") as AudioEffectPitchShift
	if pt:
		pt.pitch_scale = v["pitch"]
		TramaAudio.fx_set_enabled("pitch", absf(v["pitch"] - 1.0) > 0.01)
	var idx := AudioServer.get_bus_index(TramaAudio.BUS_FX)
	if idx != -1:
		AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(v["volume"], 0.0001)))

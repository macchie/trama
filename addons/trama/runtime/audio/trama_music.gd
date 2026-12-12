@tool
class_name TramaMusic
extends AudioStreamPlayer
## Real-time procedural music driven by a mood's "music" parameters:
## a chord progression in the mood's key/scale, played by a pad, an
## arpeggio, a bass line and an optional pulse (kick + hat).
## Continuous parameters glide when the mood changes; key, scale,
## progression and seed change on the next bar.
##
## Params (see TramaMoods.SCHEMA): enabled, volume, root, octave, scale,
## progression, tempo, density, brightness, pad, pad_wave, arp, arp_wave,
## arp_pattern, bass, bass_wave, pulse, swing, space, seed.

const MAX_VOICES := 12
const RATE := TramaAudio.RATE
const GLIDE_KEYS := ["volume", "tempo", "density", "brightness", "pad", "arp", "bass", "pulse", "swing", "space"]

## Also run inside the editor (used by editor previews).
var editor_preview := false

var _cur: Dictionary = {}
var _target: Dictionary = {}
var _pb: AudioStreamGeneratorPlayback
var _rng := RandomNumberGenerator.new()

# voices (parallel arrays for speed)
var _ph := PackedFloat32Array()
var _inc := PackedFloat32Array()
var _amp := PackedFloat32Array()
var _env := PackedFloat32Array()
var _att := PackedFloat32Array()
var _rel := PackedFloat32Array()
var _hold := PackedInt32Array()
var _state := PackedInt32Array()   # 0 off, 1 attack, 2 hold, 3 release
var _tab := PackedInt32Array()     # index into _tables
var _is_pad := PackedByteArray()
var _tables: Array = []

var _step_left := 0
var _step := 0
var _bar := 0
var _arp_i := 0
var _progression: Array = [0, 5, 3, 4]
var _scale: Array = [0, 2, 4, 5, 7, 9, 11]
var _root := 48.0
var _lp := 0.0
var _kick_env := 0.0
var _kick_ph := 0.0
var _kick_f := 0.0
var _hat_env := 0.0
var _noise := 12345
var _gain := 0.0


func _ready() -> void:
	TramaAudio.ensure_buses()
	bus = TramaAudio.BUS_MUSIC
	# Web exports default to "Sample" playback, which can't play generated
	# audio or apply bus effects (reverb). Stream playback supports both.
	playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	for w in TramaMoods.WAVES:
		_tables.append(TramaAudio.table(w))
	for arr in [_ph, _inc, _amp, _env, _att, _rel]:
		arr.resize(MAX_VOICES)
	for arr in [_hold, _state, _tab]:
		arr.resize(MAX_VOICES)
	_is_pad.resize(MAX_VOICES)
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = RATE
	gen.buffer_length = 0.35
	stream = gen
	if _target.is_empty():
		set_params(TramaMoods.get_preset("calm")["music"], true)


## Applies a mood's music section. instant=true skips the glide.
func set_params(p: Dictionary, instant := false) -> void:
	_target = p.duplicate()
	if instant or _cur.is_empty():
		_cur = p.duplicate()
		_apply_harmony()
		if instant:
			_gain = _target_gain()
	_update_reverb()


func start() -> void:
	if not playing:
		play()
		_pb = get_stream_playback()
		_step_left = 0


func stop_music() -> void:
	stop()
	_pb = null
	for v in MAX_VOICES:
		_state[v] = 0
		_env[v] = 0.0


func _target_gain() -> float:
	return float(_target.get("volume", 0.6)) if _target.get("enabled", true) else 0.0


func _process(delta: float) -> void:
	if Engine.is_editor_hint() and not editor_preview:
		return
	if _pb == null or not playing:
		return
	_glide(delta)
	var n := _pb.get_frames_available()
	if n > 0:
		if _gain < 0.0005 and _target_gain() == 0.0:
			var silence := PackedVector2Array()
			silence.resize(n)
			_pb.push_buffer(silence)  # switched off: skip the synthesis
		else:
			_pb.push_buffer(_render(n))


func _glide(delta: float) -> void:
	var k := clampf(delta * 0.6, 0.0, 1.0)
	for key in GLIDE_KEYS:
		if _target.has(key):
			_cur[key] = lerpf(float(_cur.get(key, _target[key])), float(_target[key]), k)
	for key in ["pad_wave", "arp_wave", "bass_wave", "arp_pattern", "octave", "enabled"]:
		_cur[key] = _target.get(key, _cur.get(key))


func _apply_harmony() -> void:
	_root = float(_target.get("root", 48)) + 12.0 * int(_target.get("octave", 0))
	_scale = TramaAudio.SCALES.get(_target.get("scale", "major"), TramaAudio.SCALES["major"])
	_rng.seed = int(_target.get("seed", 1)) * 7919 + int(_root) * 31 + _scale.size()
	var prog_name: String = _target.get("progression", "auto")
	var idx := TramaMoods.PROGRESSION_NAMES.find(prog_name) - 1
	if idx >= 0 and idx < TramaAudio.PROGRESSIONS.size():
		_progression = TramaAudio.PROGRESSIONS[idx]
	else:
		_progression = TramaAudio.PROGRESSIONS[_rng.randi() % TramaAudio.PROGRESSIONS.size()]
	for key in ["root", "scale", "seed", "progression", "octave"]:
		_cur[key] = _target.get(key)


func _harmony_changed() -> bool:
	for key in ["root", "scale", "seed", "progression", "octave"]:
		if _target.get(key) != _cur.get(key):
			return true
	return false


func _update_reverb() -> void:
	var idx := AudioServer.get_bus_index(TramaAudio.BUS_MUSIC)
	if idx == -1 or AudioServer.get_bus_effect_count(idx) == 0:
		return
	var rev := AudioServer.get_bus_effect(idx, 0) as AudioEffectReverb
	if rev:
		var sp := float(_target.get("space", 0.6))
		rev.room_size = 0.3 + sp * 0.65
		rev.wet = 0.08 + sp * 0.4


func _chord_note(deg: int, idx: int) -> float:
	var n := _scale.size()
	var d := deg + idx * 2
	return _root + _scale[d % n] + 12.0 * floor(d / float(n))


func _wave(key: String, fallback: String) -> int:
	return max(0, TramaMoods.WAVES.find(str(_cur.get(key, fallback))))


func _voice(note: float, table: int, amp: float, attack_s: float, hold_s: float, release_s: float, pad := false) -> void:
	var v := -1
	for i in MAX_VOICES:
		if _state[i] == 0:
			v = i
			break
	if v == -1:  # steal the quietest
		var lo := 99.0
		for i in MAX_VOICES:
			if _env[i] < lo:
				lo = _env[i]
				v = i
	_ph[v] = 0.0
	_inc[v] = TramaAudio.midi_freq(note) / RATE
	_amp[v] = amp
	_env[v] = 0.0
	_att[v] = 1.0 / max(attack_s * RATE, 1.0)
	_hold[v] = int(hold_s * RATE)
	_rel[v] = exp(-6.9 / max(release_s * RATE, 1.0))  # -60 dB over release_s
	_state[v] = 1
	_tab[v] = table
	_is_pad[v] = 1 if pad else 0


func _arp_index() -> int:
	match str(_cur.get("arp_pattern", "random")):
		"up":
			_arp_i = (_arp_i + 1) % 4
			return _arp_i
		"down":
			_arp_i = (_arp_i + 3) % 4
			return _arp_i
		"updown":
			_arp_i = (_arp_i + 1) % 6
			return _arp_i if _arp_i < 4 else 6 - _arp_i
	return _rng.randi_range(0, 3)


func _on_step() -> void:
	var tempo := float(_cur.get("tempo", 72))
	var density := float(_cur.get("density", 0.4))
	var bar_s := 240.0 / tempo
	var deg: int = _progression[_bar % _progression.size()]
	if _step == 0:
		if _bar % 4 == 0 and _harmony_changed():
			_apply_harmony()
			deg = _progression[_bar % _progression.size()]
		for v in MAX_VOICES:
			if _is_pad[v] == 1 and _state[v] != 0:
				_state[v] = 3
		var pad := float(_cur.get("pad", 0.6))
		if pad > 0.01:
			var tones := 4 if float(_cur.get("brightness", 0.5)) > 0.65 else 3
			var tw := _wave("pad_wave", "pad")
			for i in tones:
				_voice(_chord_note(deg, i) + 12.0, tw, pad * 0.16, bar_s * 0.35, bar_s * 0.55, bar_s * 0.9, true)
		var bass := float(_cur.get("bass", 0.4))
		if bass > 0.01:
			_voice(_chord_note(deg, 0) - 12.0, _wave("bass_wave", "bass"), bass * 0.32, 0.01, bar_s * 0.4, bar_s * 0.3)
	elif _step == 8 and density > 0.45:
		var bass := float(_cur.get("bass", 0.4))
		if bass > 0.01:
			_voice(_chord_note(deg, 2) - 12.0, _wave("bass_wave", "bass"), bass * 0.25, 0.01, bar_s * 0.2, bar_s * 0.2)
	# arpeggio
	var arp := float(_cur.get("arp", 0.4))
	if arp > 0.01:
		var weight := 1.0 if _step % 4 == 0 else (0.6 if _step % 2 == 0 else 0.3)
		var aw := _wave("arp_wave", "bell")
		var octave := 24.0 if _rng.randf() < float(_cur.get("brightness", 0.5)) * 0.6 else 12.0
		var rel := 0.25 + 0.6 * (1.0 - density)
		if str(_cur.get("arp_pattern", "random")) == "chord":
			if _step % 4 == 0 and _rng.randf() < density * 1.2:
				for i in 3:
					_voice(_chord_note(deg, i) + 12.0, aw, arp * 0.08, 0.004, 0.02, rel)
		elif _rng.randf() < density * weight:
			_voice(_chord_note(deg, _arp_index()) + octave, aw, arp * 0.13, 0.004, 0.02, rel)
	# pulse
	var pulse := float(_cur.get("pulse", 0.0))
	if pulse > 0.01:
		if _step % 8 == 0 or (pulse > 0.6 and _step % 4 == 0):
			_kick_env = pulse * 0.8
			_kick_f = 150.0
			_kick_ph = 0.0
		if _step % 4 == 2 and pulse > 0.3:
			_hat_env = pulse * 0.18


func _render(n: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(n)
	var tempo := float(_cur.get("tempo", 72))
	var step_len := RATE * 60.0 / tempo / 4.0
	var swing := float(_cur.get("swing", 0.0))
	var bright := float(_cur.get("brightness", 0.5))
	var lp_a := 1.0 - exp(-TAU * (350.0 + bright * bright * 7000.0) / RATE)
	var target_gain := _target_gain()
	var tables := _tables
	var size := float(TramaAudio.TABLE_SIZE)
	for i in n:
		if _step_left <= 0:
			_on_step()
			_step = (_step + 1) % 16
			if _step == 0:
				_bar += 1
				if not _cur.get("enabled", true):
					for v in MAX_VOICES:
						_state[v] = 0 if _env[v] < 0.001 else _state[v]
			# swing: even 16ths are longer, odd ones shorter
			_step_left = int(step_len * (1.0 + swing if _step % 2 == 1 else 1.0 - swing))
		_step_left -= 1
		var s := 0.0
		for v in MAX_VOICES:
			var st := _state[v]
			if st == 0:
				continue
			var e := _env[v]
			if st == 1:
				e += _att[v]
				if e >= 1.0:
					e = 1.0
					_state[v] = 2
			elif st == 2:
				_hold[v] -= 1
				if _hold[v] <= 0:
					_state[v] = 3
			else:
				e *= _rel[v]
				if e < 0.0005:
					_state[v] = 0
					e = 0.0
			_env[v] = e
			var ph := _ph[v] + _inc[v]
			if ph >= 1.0:
				ph -= 1.0
			_ph[v] = ph
			var tbl: PackedFloat32Array = tables[_tab[v]]
			s += tbl[int(ph * size)] * e * _amp[v]
		if _kick_env > 0.001:
			_kick_ph += _kick_f / RATE
			_kick_f = 45.0 + (_kick_f - 45.0) * 0.9992
			s += sin(_kick_ph * TAU) * _kick_env
			_kick_env *= 0.9993
		if _hat_env > 0.001:
			_noise = (_noise * 1103515245 + 12345) & 0x7fffffff
			s += (_noise / 1073741823.5 - 1.0) * _hat_env
			_hat_env *= 0.996
		_lp += (s - _lp) * lp_a
		_gain += (target_gain - _gain) * 0.0002
		var o := _lp * _gain * 2.4
		o = o / (1.0 + absf(o))  # soft clip
		out[i] = Vector2(o, o)
	return out

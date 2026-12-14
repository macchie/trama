@tool
class_name TramaAudio
extends RefCounted
## Shared helpers for Trama's procedural audio: audio buses, wavetables,
## scales and a WAV renderer for one-shot sounds.

const RATE := 22050.0
## Most frames a generator renders in one _process: after a slow frame the
## work is spread over the next frames instead of all landing on one.
const MAX_CHUNK := 4096
## Fewest frames worth a render call (each call has a fixed GDScript cost).
const MIN_CHUNK := 256


## Seconds of audio the generators keep ready. Longer on the web and on
## phones, where frames are less regular, so a hitch doesn't run them dry.
static func buffer_seconds() -> float:
	return 0.7 if OS.has_feature("web") or OS.has_feature("mobile") else 0.35


## How many frames a generator should render now (0 = wait for more room).
static func frames_to_render(available: int) -> int:
	return 0 if available < MIN_CHUNK else mini(available, MAX_CHUNK)
const TABLE_SIZE := 2048
const BUS_FX := "Trama FX"
const BUS_MUSIC := "Trama Music"
const BUS_TRACK := "Trama Track"
const BUS_AMBIENCE := "Trama Ambience"
const BUS_SFX := "Trama SFX"
## Effects on the FX bus, in processing order (index = effect slot).
const FX_ORDER := ["highpass", "lowpass", "distortion", "chorus", "phaser", "echo", "reverb", "pitch"]

const SCALES := {
	"major": [0, 2, 4, 5, 7, 9, 11], "minor": [0, 2, 3, 5, 7, 8, 10],
	"dorian": [0, 2, 3, 5, 7, 9, 10], "phrygian": [0, 1, 3, 5, 7, 8, 10],
	"lydian": [0, 2, 4, 6, 7, 9, 11], "mixolydian": [0, 2, 4, 5, 7, 9, 10],
	"pentatonic": [0, 2, 4, 7, 9], "harmonic_minor": [0, 2, 3, 5, 7, 8, 11]}

## Chord progressions as scale degrees.
const PROGRESSIONS := [[0, 5, 3, 4], [0, 3, 4, 0], [0, 5, 1, 4], [0, 4, 5, 3],
	[5, 3, 0, 4], [0, 2, 3, 4], [0, 6, 5, 4], [0, 3, 0, 4], [0, 5, 3, 3], [3, 4, 0, 0]]

static var _tables := {}


## Single-cycle wavetables: pad (soft saw), bell, bass, sine.
static func table(kind: String) -> PackedFloat32Array:
	if _tables.has(kind):
		return _tables[kind]
	var t := PackedFloat32Array()
	t.resize(TABLE_SIZE)
	var harmonics: Array
	match kind:
		"pad": harmonics = [[1, 1.0], [2, 0.45], [3, 0.28], [4, 0.18], [5, 0.12], [6, 0.08], [7, 0.05]]
		"bell": harmonics = [[1, 1.0], [2, 0.3], [3, 0.12], [4.2, 0.08]]
		"bass": harmonics = [[1, 1.0], [2, 0.35], [3, 0.1]]
		"square": harmonics = [[1, 1.0], [3, 0.33], [5, 0.2], [7, 0.14], [9, 0.11], [11, 0.09], [13, 0.077]]
		"saw": harmonics = [[1, 1.0], [2, 0.5], [3, 0.33], [4, 0.25], [5, 0.2], [6, 0.17], [7, 0.14], [8, 0.125], [9, 0.11]]
		"organ": harmonics = [[1, 1.0], [2, 0.7], [4, 0.45], [8, 0.2], [3, 0.15]]
		"flute": harmonics = [[1, 1.0], [2, 0.2], [3, 0.08], [4, 0.025]]
		_: harmonics = [[1, 1.0]]
	var peak := 0.0
	for i in TABLE_SIZE:
		var x := TAU * i / TABLE_SIZE
		var v := 0.0
		for h in harmonics:
			v += sin(x * h[0]) * h[1]
		t[i] = v
		peak = max(peak, abs(v))
	for i in TABLE_SIZE:
		t[i] /= peak
	_tables[kind] = t
	return t


static func midi_freq(note: float) -> float:
	return 440.0 * pow(2.0, (note - 69.0) / 12.0)


## Creates the Trama buses if missing. Music, track and ambience (and, when
## asked, sound effects) go through "Trama FX", whose effect chain is driven
## by a mood's "fx" section; "Trama Music" has its own reverb for the
## procedural music's "space".
static func ensure_buses() -> void:
	if AudioServer.get_bus_index(BUS_FX) == -1:
		AudioServer.add_bus()
		var idx := AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, BUS_FX)
		AudioServer.set_bus_send(idx, "Master")
		for kind in FX_ORDER:
			var e: AudioEffect
			match kind:
				"highpass": e = AudioEffectHighPassFilter.new()
				"lowpass": e = AudioEffectLowPassFilter.new()
				"distortion":
					e = AudioEffectDistortion.new()
					e.mode = AudioEffectDistortion.MODE_OVERDRIVE
				"chorus": e = AudioEffectChorus.new()
				"phaser": e = AudioEffectPhaser.new()
				"echo":
					e = AudioEffectDelay.new()
					e.tap2_active = false
					e.feedback_active = true
				"reverb": e = AudioEffectReverb.new()
				"pitch": e = AudioEffectPitchShift.new()
			AudioServer.add_bus_effect(idx, e)
			AudioServer.set_bus_effect_enabled(idx, AudioServer.get_bus_effect_count(idx) - 1, false)
	for name in [BUS_MUSIC, BUS_TRACK, BUS_AMBIENCE, BUS_SFX]:
		if AudioServer.get_bus_index(name) != -1:
			continue
		AudioServer.add_bus()
		var idx := AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, name)
		AudioServer.set_bus_send(idx, BUS_FX if name != BUS_SFX else "Master")
		if name == BUS_MUSIC or name == BUS_SFX:
			var rev := AudioEffectReverb.new()
			rev.room_size = 0.7 if name == BUS_MUSIC else 0.4
			rev.damping = 0.5
			rev.wet = 0.3 if name == BUS_MUSIC else 0.15
			rev.dry = 0.9
			AudioServer.add_bus_effect(idx, rev)
	# a bus can only send to buses before it: keep FX ahead of its sources
	var fx := AudioServer.get_bus_index(BUS_FX)
	for name in [BUS_MUSIC, BUS_TRACK, BUS_AMBIENCE, BUS_SFX]:
		var i := AudioServer.get_bus_index(name)
		if i != -1 and i < fx:
			AudioServer.move_bus(fx, i)
			fx = AudioServer.get_bus_index(BUS_FX)


static var _editor_users := 0


## Editor previews: take the buses while playing, release when done; the
## buses are removed when no preview needs them (they're never saved).
static func editor_acquire() -> void:
	_editor_users += 1
	ensure_buses()


static func editor_release() -> void:
	_editor_users = max(0, _editor_users - 1)
	if _editor_users == 0:
		remove_buses()


static func remove_buses() -> void:
	for name in [BUS_SFX, BUS_AMBIENCE, BUS_TRACK, BUS_MUSIC, BUS_FX]:
		var idx := AudioServer.get_bus_index(name)
		if idx != -1:
			AudioServer.remove_bus(idx)


## Returns the effect instance for an FX_ORDER kind on the FX bus.
static func fx_effect(kind: String) -> AudioEffect:
	var idx := AudioServer.get_bus_index(BUS_FX)
	var slot := FX_ORDER.find(kind)
	if idx == -1 or slot == -1 or slot >= AudioServer.get_bus_effect_count(idx):
		return null
	return AudioServer.get_bus_effect(idx, slot)


static func fx_set_enabled(kind: String, on: bool) -> void:
	var idx := AudioServer.get_bus_index(BUS_FX)
	var slot := FX_ORDER.find(kind)
	if idx != -1 and slot != -1 and slot < AudioServer.get_bus_effect_count(idx):
		if AudioServer.is_bus_effect_enabled(idx, slot) != on:
			AudioServer.set_bus_effect_enabled(idx, slot, on)


static func set_bus_volume(name: String, linear: float) -> void:
	var idx := AudioServer.get_bus_index(name)
	if idx != -1:
		AudioServer.set_bus_volume_db(idx, linear_to_db(max(linear, 0.0001)))


## Renders a mono one-shot. fn(t_seconds) -> sample in -1..1.
static func render_wav(seconds: float, fn: Callable) -> AudioStreamWAV:
	var n := int(seconds * RATE)
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	for i in n:
		var s := clampf(fn.call(i / RATE), -1.0, 1.0)
		bytes.encode_s16(i * 2, int(s * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = int(RATE)
	w.stereo = false
	w.data = bytes
	return w

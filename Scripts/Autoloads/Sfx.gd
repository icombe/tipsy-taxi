extends Node
## Procedurally synthesised sound effects (no extra audio assets needed) plus a
## small player pool for one-shots. Sounds are generated once at startup.

const MIX_RATE := 22050
const POOL_SIZE := 14

var streams: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _pool_index: int = 0
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = 1337
	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_pool.append(p)
	_build_all()

## Plays a one-shot 2D sound by name.
func play(sound_name: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var stream: AudioStream = streams.get(sound_name)
	if stream == null:
		return
	var p := _pool[_pool_index]
	_pool_index = (_pool_index + 1) % _pool.size()
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = clampf(pitch, 0.1, 4.0)
	p.play()

## Plays a positional one-shot at a world position.
func play_3d(sound_name: String, world_position: Vector3, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var stream: AudioStream = streams.get(sound_name)
	if stream == null:
		return
	var scene := get_tree().current_scene
	if scene == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.bus = "SFX"
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = clampf(pitch, 0.1, 4.0)
	p.unit_size = 18.0
	p.max_distance = 220.0
	scene.add_child(p)
	p.global_position = world_position
	p.finished.connect(p.queue_free)
	p.play()

func get_stream(sound_name: String) -> AudioStream:
	return streams.get(sound_name)

# ------------------------------------------------------------------ synthesis

func _build_all() -> void:
	streams["crash_small"] = _make(_crash(0.22, 0.6, 90.0))
	streams["crash_big"] = _make(_crash(0.55, 1.0, 55.0))
	streams["metal"] = _make(_metal(0.6))
	streams["smash"] = _make(_smash(0.25))
	streams["combo"] = _make(_blip(0.09, 880.0, 0.35))
	streams["bank"] = _make(_arpeggio([523.25, 659.25, 783.99, 1046.5], 0.07, 0.4))
	streams["rankup"] = _make(_arpeggio([392.0, 523.25, 659.25, 783.99, 1046.5, 1318.5], 0.09, 0.45))
	streams["escape"] = _make(_arpeggio([440.0, 554.37, 659.25, 880.0], 0.08, 0.4))
	streams["strike"] = _make(_strike(0.6))
	streams["boost"] = _make(_whoosh(0.7))
	streams["pickup"] = _make(_arpeggio([987.77, 1318.5], 0.06, 0.35))
	streams["beep"] = _make(_blip(0.12, 1046.5, 0.3, true))
	streams["busted"] = _make(_busted(1.2))
	streams["horn"] = _make(_horn(0.45))
	streams["land"] = _make(_crash(0.18, 0.5, 70.0))
	streams["siren"] = _make(_siren(2.4), true)
	streams["whoop"] = _make(_whoop(0.5))

func _make(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		var v := int(clampf(samples[i], -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, v)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = data
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = samples.size()
	return wav

func _buffer(duration: float) -> PackedFloat32Array:
	var buf := PackedFloat32Array()
	buf.resize(int(duration * MIX_RATE))
	return buf

func _crash(duration: float, gain: float, thump_hz: float) -> PackedFloat32Array:
	var buf := _buffer(duration)
	var lp := 0.0
	for i in buf.size():
		var t := float(i) / MIX_RATE
		var env := exp(-t * 14.0 / duration * 0.35)
		var noise := _rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, noise, 0.25)
		var thump := sin(TAU * thump_hz * t * (1.0 - t * 0.8)) * exp(-t * 18.0)
		var crunch := (_rng.randf_range(-1.0, 1.0) if _rng.randf() < 0.08 else 0.0) * exp(-t * 25.0)
		buf[i] = (lp * 0.7 * env + thump * 0.9 + crunch * 0.6) * gain
	return buf

func _metal(duration: float) -> PackedFloat32Array:
	var buf := _buffer(duration)
	var partials := [[523.0, 1.0], [1187.0, 0.6], [1873.0, 0.45], [2711.0, 0.3], [3343.0, 0.2]]
	for i in buf.size():
		var t := float(i) / MIX_RATE
		var v := 0.0
		for p in partials:
			v += sin(TAU * p[0] * t) * p[1] * exp(-t * (6.0 + p[0] * 0.003))
		v += _rng.randf_range(-1.0, 1.0) * exp(-t * 60.0) * 0.6
		buf[i] = v * 0.28
	return buf

func _smash(duration: float) -> PackedFloat32Array:
	var buf := _buffer(duration)
	var hp_prev := 0.0
	for i in buf.size():
		var t := float(i) / MIX_RATE
		var noise := _rng.randf_range(-1.0, 1.0)
		var hp := noise - hp_prev
		hp_prev = noise
		var pop := sin(TAU * (320.0 - t * 600.0) * t) * exp(-t * 30.0)
		buf[i] = (hp * 0.35 * exp(-t * 22.0) + pop * 0.6) * 0.8
	return buf

func _blip(duration: float, freq: float, gain: float, square: bool = false) -> PackedFloat32Array:
	var buf := _buffer(duration)
	for i in buf.size():
		var t := float(i) / MIX_RATE
		var env := minf(t * 200.0, 1.0) * exp(-t * 10.0 / duration * 0.3)
		var s := sin(TAU * freq * t)
		if square:
			s = signf(s) * 0.6
		buf[i] = (s + 0.3 * sin(TAU * freq * 2.0 * t)) * env * gain
	return buf

func _arpeggio(freqs: Array, note_len: float, gain: float) -> PackedFloat32Array:
	var buf := _buffer(note_len * freqs.size() + 0.25)
	for n in freqs.size():
		var start := int(n * note_len * MIX_RATE)
		var length := int((note_len + 0.25) * MIX_RATE)
		for j in length:
			var idx := start + j
			if idx >= buf.size():
				break
			var t := float(j) / MIX_RATE
			var env := minf(t * 300.0, 1.0) * exp(-t * 9.0)
			var f: float = freqs[n]
			buf[idx] += (sin(TAU * f * t) * 0.7 + sin(TAU * f * 2.0 * t) * 0.2 + sin(TAU * f * 3.0 * t) * 0.1) * env * gain
	return buf

func _strike(duration: float) -> PackedFloat32Array:
	var buf := _buffer(duration)
	var phase := 0.0
	for i in buf.size():
		var t := float(i) / MIX_RATE
		var f := lerpf(220.0, 90.0, t / duration)
		phase += TAU * f / MIX_RATE
		var saw := fmod(phase / TAU, 1.0) * 2.0 - 1.0
		buf[i] = saw * 0.35 * minf(t * 80.0, 1.0) * (1.0 - t / duration)
	return buf

func _whoosh(duration: float) -> PackedFloat32Array:
	var buf := _buffer(duration)
	var lp := 0.0
	for i in buf.size():
		var t := float(i) / MIX_RATE
		var x := t / duration
		var cutoff := lerpf(0.04, 0.5, x)
		lp = lerpf(lp, _rng.randf_range(-1.0, 1.0), cutoff)
		var env := sin(PI * x) * (1.0 - x * 0.5)
		buf[i] = lp * env * 0.9
	return buf

func _busted(duration: float) -> PackedFloat32Array:
	var buf := _buffer(duration)
	for i in buf.size():
		var t := float(i) / MIX_RATE
		var f := 440.0 if fmod(t, 0.3) < 0.15 else 349.23
		var s := signf(sin(TAU * f * t)) * 0.25 + sin(TAU * f * 0.5 * t) * 0.2
		buf[i] = s * (1.0 - t / duration)
	return buf

func _horn(duration: float) -> PackedFloat32Array:
	var buf := _buffer(duration)
	for i in buf.size():
		var t := float(i) / MIX_RATE
		var env := minf(t * 60.0, 1.0) * minf((duration - t) * 30.0, 1.0)
		var a := signf(sin(TAU * 349.23 * t))
		var b := signf(sin(TAU * 440.0 * t))
		buf[i] = (a + b) * 0.16 * env
	return buf

func _siren(duration: float) -> PackedFloat32Array:
	# Classic US "wail": slow sweep up and down, seamless loop.
	var buf := _buffer(duration)
	var phase := 0.0
	for i in buf.size():
		var t := float(i) / MIX_RATE
		var sweep := 0.5 - 0.5 * cos(TAU * t / duration)
		var f := lerpf(640.0, 1380.0, sweep)
		phase += TAU * f / MIX_RATE
		var s := sin(phase) * 0.6 + sin(phase * 2.0) * 0.15 + sin(phase * 3.0) * 0.08
		buf[i] = s * 0.55
	return buf

func _whoop(duration: float) -> PackedFloat32Array:
	var buf := _buffer(duration)
	var phase := 0.0
	for i in buf.size():
		var t := float(i) / MIX_RATE
		var x := t / duration
		var f := lerpf(500.0, 1500.0, x * x)
		phase += TAU * f / MIX_RATE
		buf[i] = sin(phase) * 0.45 * minf(t * 100.0, 1.0) * (1.0 - x)
	return buf

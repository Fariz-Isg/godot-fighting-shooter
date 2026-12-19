extends RefCounted
## Lightweight procedural retro synth SFX generator (100% WebGL / Compatibility safe).
## Synthesizes crisp PCM WAV clips in memory and plays them on the "SFX" AudioServer bus.

static var _cache: Dictionary = {}


static func play(parent: Node, sfx_name: String, world_pos: Vector3 = Vector3.ZERO, spatial: bool = false, volume_db: float = -4.0) -> void:
	if parent == null:
		return
	var stream: AudioStreamWAV = _get_or_build(sfx_name)
	if stream == null:
		return

	var bus_name: String = "SFX" if AudioServer.get_bus_index("SFX") != -1 else "Master"
	if spatial:
		var p3d := AudioStreamPlayer3D.new()
		p3d.stream = stream
		p3d.bus = bus_name
		p3d.volume_db = volume_db
		p3d.max_distance = 45.0
		parent.add_child(p3d)
		p3d.global_position = world_pos
		p3d.finished.connect(p3d.queue_free)
		p3d.play()
	else:
		var p := AudioStreamPlayer.new()
		p.stream = stream
		p.bus = bus_name
		p.volume_db = volume_db
		parent.add_child(p)
		p.finished.connect(p.queue_free)
		p.play()


static func _get_or_build(sfx_name: String) -> AudioStreamWAV:
	if _cache.has(sfx_name):
		return _cache[sfx_name]
	var wav: AudioStreamWAV = null
	match sfx_name:
		"heal":
			wav = _synth_sweep(440.0, 880.0, 0.24, 0.35, false)
		"jump_pad":
			wav = _synth_sweep(180.0, 740.0, 0.28, 0.42, true)
		"overcharge":
			wav = _synth_chord([523.25, 659.25, 783.99, 1046.5], 0.38, 0.35)
		"explosion":
			wav = _synth_noise_boom(0.42, 0.55)
		"teleport":
			wav = _synth_sweep(980.0, 260.0, 0.26, 0.38, false)
		"lava":
			wav = _synth_noise_boom(0.24, 0.42)
		_:
			wav = _synth_sweep(320.0, 480.0, 0.12, 0.3, false)
	_cache[sfx_name] = wav
	return wav


static func _synth_sweep(f0: float, f1: float, dur: float, amp: float, square: bool) -> AudioStreamWAV:
	var rate: int = 22050
	var count: int = int(rate * dur)
	var data := PackedByteArray()
	data.resize(count * 2)
	var phase: float = 0.0
	for i in range(count):
		var t: float = float(i) / float(count)
		var freq: float = lerpf(f0, f1, t)
		phase += TAU * freq / float(rate)
		var s: float = (1.0 if sin(phase) >= 0.0 else -1.0) if square else sin(phase)
		var env: float = (1.0 - t) * minf(1.0, t * 25.0)
		var sample: int = clampi(int(s * env * amp * 32767.0), -32768, 32767)
		data.encode_s16(i * 2, sample)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	return wav


static func _synth_chord(freqs: Array, dur: float, amp: float) -> AudioStreamWAV:
	var rate: int = 22050
	var count: int = int(rate * dur)
	var data := PackedByteArray()
	data.resize(count * 2)
	var inv_n: float = 1.0 / maxf(1.0, float(freqs.size()))
	for i in range(count):
		var t: float = float(i) / float(count)
		var time_sec: float = float(i) / float(rate)
		var sum: float = 0.0
		for f in freqs:
			sum += sin(TAU * float(f) * time_sec)
		var env: float = (1.0 - t * 0.85) * minf(1.0, t * 20.0)
		var sample: int = clampi(int(sum * inv_n * env * amp * 32767.0), -32768, 32767)
		data.encode_s16(i * 2, sample)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	return wav


static func _synth_noise_boom(dur: float, amp: float) -> AudioStreamWAV:
	var rate: int = 22050
	var count: int = int(rate * dur)
	var data := PackedByteArray()
	data.resize(count * 2)
	var lp: float = 0.0
	var phase: float = 0.0
	for i in range(count):
		var t: float = float(i) / float(count)
		var white: float = randf_range(-1.0, 1.0)
		lp = lerpf(lp, white, 0.16)
		phase += TAU * lerpf(110.0, 34.0, t) / float(rate)
		var sub: float = sin(phase) * 0.65
		var env: float = pow(1.0 - t, 1.7)
		var sample: int = clampi(int((lp * 0.8 + sub) * env * amp * 32767.0), -32768, 32767)
		data.encode_s16(i * 2, sample)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	return wav

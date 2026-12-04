extends Node
## Procedural sound: every sound in the game is synthesised here at startup, so there are no
## audio files to manage. Sword swishes, flesh and armour impacts, the ringing deflect "kin",
## the evening cicadas (higurashi), wind, and the taiko drums for boss fights.

const RATE := 22050

var streams := {}
var players: Array = []
var next_player := 0
var amb_cicada: AudioStreamPlayer
var amb_wind: AudioStreamPlayer
var music: AudioStreamPlayer
var rng := RandomNumberGenerator.new()
var music_on := false


func _ready() -> void:
	rng.seed = 11
	for i in 20:
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)
	_build()
	amb_cicada = _loop_player("cicadas", -15.0)
	amb_wind = _loop_player("wind", -13.0)
	music = _loop_player("taiko", -80.0)


func _process(delta: float) -> void:
	music.volume_db = move_toward(music.volume_db, -7.0 if music_on else -80.0, 30.0 * delta)


func play(sound: String, vol_db: float = 0.0, pitch_var: float = 0.06, pitch: float = 1.0) -> void:
	if not streams.has(sound):
		return
	var p: AudioStreamPlayer = players[next_player]
	next_player = (next_player + 1) % players.size()
	p.stream = streams[sound]
	p.volume_db = vol_db
	p.pitch_scale = pitch * (1.0 + rng.randf_range(-pitch_var, pitch_var))
	p.play()


## 0 = full evening chorus, 1 = inside the Night Box: the cicadas fall silent.
func set_night(amount: float) -> void:
	amb_cicada.volume_db = lerpf(-15.0, -70.0, clampf(amount, 0.0, 1.0))


func _loop_player(sound: String, vol: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = streams[sound]
	p.volume_db = vol
	add_child(p)
	p.play()
	return p


# ======================================================================
func _build() -> void:
	streams["swing_light"] = _wav(_swoosh(0.17, 2600.0, 700.0, 0.55))
	streams["swing_heavy"] = _wav(_swoosh(0.34, 1500.0, 260.0, 0.75))
	streams["swing_charged"] = _wav(_mix([_swoosh(0.42, 1900.0, 200.0, 0.8), _thump(0.3, 70.0, 35.0, 0.35, 0.0)]))
	streams["enemy_swing"] = _wav(_swoosh(0.22, 1700.0, 500.0, 0.45))
	streams["hit"] = _wav(_mix([_thump(0.16, 140.0, 55.0, 0.8, 0.012), _noise_burst(0.07, 0.5, 3200.0)]))
	streams["hit_heavy"] = _wav(_mix([_thump(0.32, 110.0, 38.0, 1.0, 0.02), _noise_burst(0.12, 0.6, 1800.0)]))
	streams["hurt"] = _wav(_mix([_thump(0.22, 90.0, 40.0, 0.9, 0.015), _noise_burst(0.1, 0.35, 900.0)]))
	streams["deflect"] = _wav(_mix([_metal([2093.0, 3047.0, 4410.0, 5870.0], [0.55, 0.35, 0.22, 0.14], 0.8, 0.5), _noise_burst(0.02, 0.6, 6000.0)]))
	streams["block"] = _wav(_mix([_metal([880.0, 1330.0, 2010.0], [0.16, 0.1, 0.07], 0.3, 0.45), _thump(0.1, 120.0, 70.0, 0.4, 0.01)]))
	streams["posture_break"] = _wav(_mix([_metal([196.0, 293.0, 412.0, 587.0, 1203.0], [1.4, 1.0, 0.8, 0.6, 0.4], 1.6, 0.42), _thump(0.5, 80.0, 30.0, 0.8, 0.03)]))
	streams["finisher"] = _wav(_mix([_thump(0.45, 120.0, 30.0, 1.0, 0.03), _swoosh(0.3, 3000.0, 400.0, 0.5), _chime([987.8, 1318.5, 1760.0], 0.07, 0.25)]))
	streams["warn"] = _wav(_metal([1760.0, 2637.0, 3520.0], [0.5, 0.3, 0.2], 0.6, 0.4))
	streams["roll"] = _wav(_swoosh(0.26, 600.0, 220.0, 0.35))
	streams["step"] = _wav(_noise_burst(0.05, 0.22, 700.0))
	streams["night_open"] = _wav(_mix([_swell(0.9, 55.0, 0.6), _chime([392.0, 587.3, 784.0, 1174.7], 0.12, 0.25)]))
	streams["night_close"] = _wav(_swell(0.5, 45.0, 0.35))
	streams["embers"] = _wav(_chime([659.3, 784.0, 987.8, 1318.5, 1568.0], 0.06, 0.28))
	streams["rest"] = _wav(_chime([293.7, 440.0, 587.3, 659.3, 880.0], 0.16, 0.3))
	streams["level"] = _wav(_chime([523.3, 659.3, 784.0, 1046.5], 0.05, 0.3))
	streams["death"] = _wav(_mix([_swell(2.2, 41.0, 0.7), _metal([110.0, 164.8, 220.0], [2.0, 1.5, 1.2], 2.2, 0.25)]))
	streams["victory"] = _wav(_mix([_metal([261.6, 392.0, 523.3, 784.0], [2.4, 2.0, 1.6, 1.2], 2.6, 0.3), _chime([523.3, 659.3, 784.0, 1046.5, 1318.5], 0.18, 0.25)]))
	streams["roar"] = _wav(_roar(1.1))
	streams["cicadas"] = _wav(_cicadas(4.0), true)
	streams["wind"] = _wav(_wind(6.0), true)
	streams["taiko"] = _wav(_taiko(), true)


# ---------------- building blocks ----------------
func _env(t: float, dur: float, attack: float) -> float:
	if t < attack:
		return t / attack
	return pow(1.0 - (t - attack) / maxf(dur - attack, 0.0001), 2.0)


func _swoosh(dur: float, f0: float, f1: float, amp: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var low := 0.0
	var band := 0.0
	for i in n:
		var t := float(i) / n
		var fc := lerpf(f0, f1, t)
		var f := 2.0 * sin(PI * fc / RATE)
		var x := rng.randf_range(-1.0, 1.0)
		low += f * band
		var high := x - low - 0.6 * band
		band += f * high
		out[i] = band * amp * _env(t, 1.0, 0.25)
	return out


func _thump(dur: float, f0: float, f1: float, amp: float, click: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		var u := float(i) / n
		var f := f0 * pow(f1 / f0, u)
		ph += TAU * f / RATE
		var v := sin(ph) * exp(-u * 4.5) * amp
		if t < click:
			v += rng.randf_range(-1.0, 1.0) * (1.0 - t / click) * 0.7
		out[i] = v
	return out


func _noise_burst(dur: float, amp: float, cutoff: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var low := 0.0
	var a := clampf(cutoff / RATE * 6.0, 0.01, 1.0)
	for i in n:
		low += (rng.randf_range(-1.0, 1.0) - low) * a
		out[i] = low * amp * exp(-float(i) / n * 5.0) * 2.0
	return out


func _metal(freqs: Array, decays: Array, dur: float, amp: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var v := 0.0
		for k in freqs.size():
			v += sin(TAU * float(freqs[k]) * t) * exp(-t / float(decays[k]))
		out[i] = v * amp / freqs.size() * 2.0
	return out


func _chime(notes: Array, gap: float, amp: float) -> PackedFloat32Array:
	var dur := gap * notes.size() + 1.2
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for k in notes.size():
		var start := int(k * gap * RATE)
		var f: float = notes[k]
		for i in range(start, n):
			var t := float(i - start) / RATE
			out[i] += (sin(TAU * f * t) + 0.3 * sin(TAU * f * 2.01 * t)) * exp(-t / 0.45) * amp * 0.5
	return out


func _swell(dur: float, f: float, amp: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var low := 0.0
	for i in n:
		var u := float(i) / n
		var t := float(i) / RATE
		low += (rng.randf_range(-1.0, 1.0) - low) * 0.02
		var e := sin(PI * u)
		out[i] = (sin(TAU * f * t) * 0.7 + sin(TAU * f * 1.5 * t) * 0.3 + low * 3.0) * e * amp
	return out


func _roar(dur: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var low := 0.0
	var ph := 0.0
	for i in n:
		var u := float(i) / n
		low += (rng.randf_range(-1.0, 1.0) - low) * 0.08
		var f := 70.0 + 25.0 * sin(u * 9.0)
		ph += TAU * f / RATE
		out[i] = (sin(ph) * 0.5 + signf(sin(ph)) * 0.15 + low * 2.0) * sin(PI * u) * 0.7
	return out


# Higurashi, the evening cicada: bursts of fast pulses that fade, layered at three pitches.
func _cicadas(dur: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var voices := [[4300.0, 9.0, 0.0, 0.10], [3900.0, 7.5, 1.3, 0.07], [5100.0, 11.0, 2.4, 0.05]]
	for v in voices:
		var f: float = v[0]
		var rate: float = v[1]
		var offset: float = v[2]
		var amp: float = v[3]
		for i in n:
			var t := float(i) / RATE
			var tt := fmod(t + offset, dur)
			var phrase := fmod(tt, 2.0) / 2.0               # a 2 s phrase that fades out
			var pulse := pow(maxf(sin(TAU * rate * t), 0.0), 6.0)
			out[i] += sin(TAU * f * t) * pulse * (1.0 - phrase) * amp
	return out


func _wind(dur: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var low := 0.0
	var low2 := 0.0
	for i in n:
		var u := float(i) / n
		low += (rng.randf_range(-1.0, 1.0) - low) * 0.03
		low2 += (low - low2) * 0.05
		var gust := 0.55 + 0.3 * sin(TAU * u) + 0.15 * sin(TAU * u * 3.0)
		out[i] = low2 * 5.0 * gust
	# Cross-fade the ends so the loop is seamless.
	var fade := int(0.4 * RATE)
	for i in fade:
		var w := float(i) / fade
		out[i] = out[i] * w + out[n - fade + i] * (1.0 - w)
	return out


# Two-bar taiko pattern for boss fights.
func _taiko() -> PackedFloat32Array:
	var bar := 2.4
	var n := int(bar * 2.0 * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var hits := [[0.0, 1.0], [0.6, 0.55], [0.9, 0.5], [1.2, 0.9], [1.8, 0.6], [2.4, 1.0], [3.0, 0.55], [3.3, 0.5], [3.6, 0.9], [4.05, 0.45], [4.2, 0.6], [4.5, 0.7]]
	for h in hits:
		var drum := _thump(0.5, 95.0, 42.0, float(h[1]) * 0.9, 0.01)
		var start := int(float(h[0]) * RATE)
		for i in drum.size():
			if start + i < n:
				out[start + i] += drum[i]
	return out


func _mix(parts: Array) -> PackedFloat32Array:
	var n := 0
	for p in parts:
		n = maxi(n, p.size())
	var out := PackedFloat32Array()
	out.resize(n)
	for p in parts:
		for i in p.size():
			out[i] += p[i]
	return out


func _wav(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = samples.size()
	return w

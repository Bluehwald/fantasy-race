extends Node
class_name Sfx
## Tiny procedural sound kit, so the prototype has punchy feedback with no audio assets.

const RATE := 22050

var sounds := {}
var players: Array[AudioStreamPlayer] = []
var next := 0
var wind: AudioStreamPlayer

func _ready() -> void:
	sounds["step"] = _thump(70.0, 0.09, 0.5, 0.25)
	sounds["jump"] = _sweep(220.0, 520.0, 0.16, 0.35)
	sounds["land"] = _thump(55.0, 0.2, 0.9, 0.5)
	sounds["kick"] = _sweep(300.0, 900.0, 0.14, 0.4, 0.3)
	sounds["boost"] = _sweep(180.0, 1200.0, 0.45, 0.35, 0.15)
	sounds["bonk"] = _thump(90.0, 0.18, 1.0, 0.8)
	sounds["beep"] = _tone(660.0, 0.15, 0.3)
	sounds["go"] = _tone(990.0, 0.4, 0.3)
	sounds["check"] = _tone(1320.0, 0.12, 0.25)
	sounds["pop"] = _thump(120.0, 0.35, 1.0, 0.75)
	sounds["throw"] = _sweep(500.0, 260.0, 0.1, 0.3, 0.5)
	sounds["fall"] = _sweep(600.0, 120.0, 0.6, 0.3)
	for i in 10:
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)
	wind = AudioStreamPlayer.new()
	wind.stream = _noise_loop()
	wind.volume_db = -60.0
	add_child(wind)
	wind.play()

func play(name: String, volume_db := 0.0, pitch := 1.0) -> void:
	if not sounds.has(name):
		return
	var p := players[next]
	next = (next + 1) % players.size()
	p.stream = sounds[name]
	p.volume_db = volume_db
	p.pitch_scale = pitch * randf_range(0.95, 1.05)
	p.play()

func set_wind(amount: float) -> void:
	wind.volume_db = lerpf(-50.0, -14.0, clampf(amount, 0.0, 1.0))
	wind.pitch_scale = lerpf(0.6, 1.4, clampf(amount, 0.0, 1.0))

func _make(samples: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = samples.size()
	return w

func _thump(freq: float, dur: float, vol: float, noise: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / n
		var f := freq * (1.0 + (1.0 - t) * 1.5)
		ph += TAU * f / RATE
		var env := pow(1.0 - t, 3.0)
		s[i] = (sin(ph) * (1.0 - noise) + randf_range(-1, 1) * noise * (1.0 - t)) * env * vol
	return _make(s)

func _sweep(f0: float, f1: float, dur: float, vol: float, noise := 0.0) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / n
		ph += TAU * lerpf(f0, f1, t) / RATE
		var env := minf(t * 20.0, 1.0) * pow(1.0 - t, 1.5)
		var wave := (1.0 if sin(ph) > 0.0 else -1.0) * 0.4 + sin(ph) * 0.6
		s[i] = (wave * (1.0 - noise) + randf_range(-1, 1) * noise) * env * vol
	return _make(s)

func _tone(freq: float, dur: float, vol: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / n
		s[i] = (1.0 if sin(TAU * freq * i / RATE) > 0.0 else -1.0) * vol * minf(t * 40.0, 1.0) * (1.0 - t)
	return _make(s)

func _noise_loop() -> AudioStreamWAV:
	var n := RATE
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	for i in n:
		lp = lerpf(lp, randf_range(-1, 1), 0.08)
		s[i] = lp * 1.6
	# crossfade ends to avoid a click at the loop point
	var fade := 2000
	for i in fade:
		var a := float(i) / fade
		s[i] = s[i] * a + s[n - fade + i] * (1.0 - a)
	var w := _make(s, true)
	w.loop_end = n - fade
	return w

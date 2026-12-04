# res://autoload/AudioManager.gd
extends Node

var sfx_players: Dictionary = {}

func _ready() -> void:
	_create_click_sfx()
	_create_gem_sfx()
	_create_error_sfx()
	_create_victory_sfx()
	_create_hint_sfx()
	_create_defeat_sfx()

func _create_wav(num_samples: int, sample_hz: int, samples_f: PackedFloat32Array) -> AudioStreamWAV:
	var wav = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_hz
	wav.stereo = false
	var data = PackedByteArray()
	data.resize(num_samples * 2)
	for i in range(num_samples):
		var v = clampf(samples_f[i], -1.0, 1.0)
		var ival = int(v * 32760.0)
		data.encode_s16(i * 2, ival)
	wav.data = data
	return wav

func _register_player(s_name: String, wav: AudioStreamWAV) -> void:
	var player = AudioStreamPlayer.new()
	player.stream = wav
	add_child(player)
	sfx_players[s_name] = player

func _create_click_sfx() -> void:
	# Clic tactile doux et feutré (pop bois/bulle très satisfaisant, court et net)
	var hz = 22050
	var dur = 0.028
	var n = int(hz * dur)
	var samples = PackedFloat32Array()
	samples.resize(n)
	for i in range(n):
		var t = float(i) / hz
		var f = 680.0 * exp(-t * 55.0)
		var env = exp(-t * 90.0)
		var val = sin(2.0 * PI * f * t) * env * 0.40
		samples[i] = val
	_register_player("click", _create_wav(n, hz, samples))

func _create_gem_sfx() -> void:
	# Goutte de cristal pure et chaleureuse (note unique cristalline, douce et résonnante)
	var hz = 22050
	var dur = 0.22
	var n = int(hz * dur)
	var samples = PackedFloat32Array()
	samples.resize(n)
	var f0 = 987.77 # Si5
	for i in range(n):
		var t = float(i) / hz
		var env = exp(-t * 14.0)
		var val = sin(2.0 * PI * f0 * t) * env * 0.42
		# Touche d'harmonique pour la brillance sans être strident
		val += sin(2.0 * PI * (f0 * 2.0) * t) * (env * env) * 0.12
		samples[i] = val
	_register_player("gem", _create_wav(n, hz, samples))

func _create_error_sfx() -> void:
	# Petit tap sourd discret (pas d'agression, juste un refus feutré)
	var hz = 22050
	var dur = 0.11
	var n = int(hz * dur)
	var samples = PackedFloat32Array()
	samples.resize(n)
	for i in range(n):
		var t = float(i) / hz
		var env = exp(-t * 26.0)
		var f = 135.0 * exp(-t * 15.0)
		var val = sin(2.0 * PI * f * t) * env * 0.35
		samples[i] = val
	_register_player("error", _create_wav(n, hz, samples))

func _create_victory_sfx() -> void:
	# Accord 3 notes court et chaleureux (C5 -> E5 -> G5 doux, sobre et élégant)
	var hz = 22050
	var dur = 0.38
	var n = int(hz * dur)
	var samples = PackedFloat32Array()
	samples.resize(n)
	var notes = [
		{"t0": 0.00, "f": 523.25, "amp": 0.28},
		{"t0": 0.08, "f": 659.25, "amp": 0.30},
		{"t0": 0.16, "f": 783.99, "amp": 0.35}
	]
	for i in range(n):
		var t = float(i) / hz
		var val = 0.0
		for item in notes:
			if t >= item["t0"]:
				var dt = t - item["t0"]
				var env = exp(-dt * 11.0)
				val += sin(2.0 * PI * item["f"] * dt) * env * item["amp"]
		samples[i] = val
	_register_player("victory", _create_wav(n, hz, samples))

func _create_hint_sfx() -> void:
	# Double ping marimba doux
	var hz = 22050
	var dur = 0.20
	var n = int(hz * dur)
	var samples = PackedFloat32Array()
	samples.resize(n)
	var notes = [
		{"t0": 0.00, "f": 783.99, "amp": 0.28},
		{"t0": 0.07, "f": 1046.50, "amp": 0.32}
	]
	for i in range(n):
		var t = float(i) / hz
		var val = 0.0
		for item in notes:
			if t >= item["t0"]:
				var dt = t - item["t0"]
				var env = exp(-dt * 16.0)
				val += sin(2.0 * PI * item["f"] * dt) * env * item["amp"]
		samples[i] = val
	_register_player("hint", _create_wav(n, hz, samples))

func _create_defeat_sfx() -> void:
	# Petite descente 2 notes feutrée et calme
	var hz = 22050
	var dur = 0.26
	var n = int(hz * dur)
	var samples = PackedFloat32Array()
	samples.resize(n)
	var notes = [
		{"t0": 0.00, "f": 440.0, "amp": 0.26},
		{"t0": 0.09, "f": 349.2, "amp": 0.28}
	]
	for i in range(n):
		var t = float(i) / hz
		var val = 0.0
		for item in notes:
			if t >= item["t0"]:
				var dt = t - item["t0"]
				var env = exp(-dt * 13.0)
				val += sin(2.0 * PI * item["f"] * dt) * env * item["amp"]
		samples[i] = val
	_register_player("defeat", _create_wav(n, hz, samples))

func vibrate(duration_ms: int = 50) -> void:
	if not SaveManager.vibrations_enabled:
		return
	Input.vibrate_handheld(duration_ms)

func play(sound_name: String) -> void:
	match sound_name:
		"click": vibrate(40)
		"gem": vibrate(60)
		"error": vibrate(120)
		"victory": vibrate(250)
		"defeat": vibrate(150)
		"hint": vibrate(50)

	if not SaveManager.sfx_enabled:
		return
	if sfx_players.has(sound_name):
		sfx_players[sound_name].play()


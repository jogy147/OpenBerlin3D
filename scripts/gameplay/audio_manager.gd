extends Node
## Pure-GDScript Procedural Sound & Audio Engine for OpenBerlin3D 0.3 (100% copyright-free).
## Synthesizes crisp WAV loops & SFX at startup: dynamic car/bus engine RPM, tire drift screech,
## German two-tone Police Martinshorn (Tatü-Tata), rain/city ambience, crashes, horns, footsteps,
## cash register, robbery alarm, and mission chimes.

const RATE := 22050

var muted := false
var engine_player: AudioStreamPlayer
var screech_player: AudioStreamPlayer
var siren_player: AudioStreamPlayer
var rain_player: AudioStreamPlayer
var radio_player: AudioStreamPlayer
var radio_station := 0 # 0=AUS, 1=Berlin Techno FM, 2=Spree Lo-Fi, 3=Kiez Synthwave
var radio_streams: Array[AudioStreamWAV] = []
var sfx_pool: Array[AudioStreamPlayer] = []
const RADIO_NAMES := ["Radio AUS", "BERLIN TECHNO FM", "SPREE LO-FI CHILL", "KIEZ SYNTHWAVE"]
var sfx_idx := 0

var wav_crash: AudioStreamWAV
var wav_door: AudioStreamWAV
var wav_horn_car: AudioStreamWAV
var wav_horn_bus: AudioStreamWAV
var wav_cash: AudioStreamWAV
var wav_alarm: AudioStreamWAV
var wav_mission_ok: AudioStreamWAV
var wav_mission_step: AudioStreamWAV
var wav_step: AudioStreamWAV
var wav_taser: AudioStreamWAV
var wav_glass: AudioStreamWAV

var step_accum := 0.0

func _ready() -> void:
	engine_player = _make_loop_player(_synth_engine_loop(), -24.0)
	screech_player = _make_loop_player(_synth_screech_loop(), -40.0)
	siren_player = _make_loop_player(_synth_martinshorn_loop(), -40.0)
	rain_player = _make_loop_player(_synth_rain_loop(), -40.0)
	radio_streams = [_synth_radio_techno(), _synth_radio_lofi(), _synth_radio_synthwave()]
	radio_player = AudioStreamPlayer.new()
	radio_player.volume_db = -14.0
	add_child(radio_player)

	wav_crash = _synth_crash()
	wav_door = _synth_door()
	wav_horn_car = _synth_horn(392.0, 493.88, 0.36)
	wav_horn_bus = _synth_horn(165.0, 207.65, 0.55)
	wav_cash = _synth_chime([1046.5, 1396.9, 1760.0], 0.08)
	wav_alarm = _synth_alarm()
	wav_mission_ok = _synth_chime([523.25, 659.25, 783.99, 1046.5], 0.11)
	wav_mission_step = _synth_chime([587.33, 880.0], 0.09)
	wav_step = _synth_step()
	wav_taser = _synth_taser()
	wav_glass = _synth_glass()

	for _i in range(6):
		var p := AudioStreamPlayer.new()
		add_child(p)
		sfx_pool.append(p)

func toggle_mute() -> bool:
	muted = not muted
	AudioServer.set_bus_mute(0, muted)
	return muted

func cycle_radio() -> String:
	radio_station = (radio_station + 1) % RADIO_NAMES.size()
	if radio_station == 0:
		radio_player.stop()
	else:
		radio_player.stream = radio_streams[radio_station - 1]
		radio_player.play()
	return RADIO_NAMES[radio_station]

func update_continuous(delta: float, in_car: bool, car_speed: float, car_max_speed: float, is_bus: bool, is_drifting: bool, siren_active: bool, rain_level: float, walking_speed: float) -> void:
	if muted:
		return
	# 1. Vehicle engine RPM pitch & rumble + Kiez-Autoradio
	if in_car:
		if not engine_player.playing:
			engine_player.play()
		if radio_station > 0 and not radio_player.playing:
			radio_player.stream = radio_streams[radio_station - 1]
			radio_player.play()
		var ratio := clampf(absf(car_speed) / maxf(car_max_speed, 10.0), 0.0, 1.2)
		var base_pitch := 0.55 if is_bus else 0.85
		engine_player.pitch_scale = lerpf(engine_player.pitch_scale, base_pitch + ratio * (0.95 if is_bus else 1.45), clampf(delta * 8.0, 0.0, 1.0))
		engine_player.volume_db = lerpf(engine_player.volume_db, lerpf(-20.0, -9.5, ratio), clampf(delta * 8.0, 0.0, 1.0))
	else:
		if engine_player.playing:
			engine_player.stop()
		if radio_player.playing:
			radio_player.stop()

	# 2. Drift / Handbrake tire screech
	if in_car and is_drifting and absf(car_speed) > 6.5:
		if not screech_player.playing:
			screech_player.play()
		screech_player.volume_db = lerpf(screech_player.volume_db, -14.0, clampf(delta * 10.0, 0.0, 1.0))
	elif screech_player.playing:
		screech_player.volume_db = lerpf(screech_player.volume_db, -44.0, clampf(delta * 10.0, 0.0, 1.0))
		if screech_player.volume_db < -38.0:
			screech_player.stop()

	# 3. German Police Martinshorn (Tatü-Tata)
	if siren_active:
		if not siren_player.playing:
			siren_player.play()
		siren_player.volume_db = lerpf(siren_player.volume_db, -13.0, clampf(delta * 6.0, 0.0, 1.0))
	elif siren_player.playing:
		siren_player.volume_db = lerpf(siren_player.volume_db, -44.0, clampf(delta * 6.0, 0.0, 1.0))
		if siren_player.volume_db < -38.0:
			siren_player.stop()

	# 4. Berlin Rain & City Ambience
	if rain_level > 0.05:
		if not rain_player.playing:
			rain_player.play()
		rain_player.volume_db = lerpf(-34.0, -14.0, clampf(rain_level, 0.0, 1.0))
	elif rain_player.playing:
		rain_player.stop()

	# 5. Footsteps when walking on foot
	if not in_car and walking_speed > 0.6:
		step_accum += delta * (3.3 if walking_speed > 5.5 else 2.1)
		if step_accum >= 1.0:
			step_accum = 0.0
			_play_sfx(wav_step, -18.0, randf_range(0.90, 1.12))
	else:
		step_accum = 0.6

func play_crash(intensity: float = 0.6) -> void:
	_play_sfx(wav_crash, lerpf(-18.0, -5.0, clampf(intensity, 0.1, 1.0)), randf_range(0.82, 1.12))

func play_door() -> void:
	_play_sfx(wav_door, -12.0, randf_range(0.95, 1.08))

func play_horn(is_bus: bool = false) -> void:
	_play_sfx(wav_horn_bus if is_bus else wav_horn_car, -11.0, 1.0)

func play_cash() -> void:
	_play_sfx(wav_cash, -10.0, 1.0)

func play_alarm() -> void:
	_play_sfx(wav_alarm, -9.0, 1.0)

func play_mission(complete: bool) -> void:
	_play_sfx(wav_mission_ok if complete else wav_mission_step, -10.0, 1.0)

func play_taser() -> void:
	_play_sfx(wav_taser, -9.0, randf_range(0.92, 1.08))

func play_glass_break() -> void:
	_play_sfx(wav_glass, -7.0, randf_range(0.95, 1.05))

func _play_sfx(wav: AudioStreamWAV, vol_db: float, pitch: float) -> void:
	if muted or wav == null or sfx_pool.is_empty():
		return
	var p := sfx_pool[sfx_idx]
	sfx_idx = (sfx_idx + 1) % sfx_pool.size()
	p.stream = wav
	p.volume_db = vol_db
	p.pitch_scale = pitch
	p.play()

func _make_loop_player(wav: AudioStreamWAV, vol_db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = wav
	p.volume_db = vol_db
	add_child(p)
	return p

func _pack_wav(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in range(samples.size()):
		var v := clampi(int(samples[i] * 32767.0), -32767, 32767)
		bytes[i * 2] = v & 0xFF
		bytes[i * 2 + 1] = (v >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = bytes
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = samples.size()
	return wav

func _synth_engine_loop() -> AudioStreamWAV:
	# Seamless 0.5s warm low-frequency harmonic car engine loop (fundamental 64 Hz)
	var n := int(RATE * 0.5)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in range(n):
		var t := float(i) / float(RATE)
		var v := sin(TAU * 64.0 * t) * 0.45 + sin(TAU * 128.0 * t) * 0.28 + sin(TAU * 192.0 * t) * 0.14 + sin(TAU * 32.0 * t) * 0.20
		s[i] = clampf(v * 0.55, -0.9, 0.9)
	return _pack_wav(s, true)

func _synth_screech_loop() -> AudioStreamWAV:
	var n := int(RATE * 0.4)
	var s := PackedFloat32Array()
	s.resize(n)
	var prev := 0.0
	for i in range(n):
		var t := float(i) / float(RATE)
		var tone := sin(TAU * 1420.0 * t) * 0.35 + sin(TAU * 1890.0 * t) * 0.25
		var noise := randf_range(-0.35, 0.35)
		var v := (tone + noise) * 0.5
		prev = prev * 0.3 + v * 0.7
		s[i] = clampf(prev, -0.8, 0.8)
	return _pack_wav(s, true)

func _synth_martinshorn_loop() -> AudioStreamWAV:
	# Authentic German Police Tatü-Tata (440 Hz A4 -> 587.33 Hz D5, 0.92s loop)
	var dur := 0.92
	var n := int(RATE * dur)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in range(n):
		var t := float(i) / float(RATE)
		var freq := 440.0 if t < dur * 0.5 else 587.33
		var v := sin(TAU * freq * t) * 0.42 + sin(TAU * freq * 2.0 * t) * 0.14 + sin(TAU * freq * 3.0 * t) * 0.06
		s[i] = v * 0.65
	return _pack_wav(s, true)

func _synth_rain_loop() -> AudioStreamWAV:
	var n := int(RATE * 1.2)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	for i in range(n):
		var wn := randf_range(-1.0, 1.0)
		lp = lp * 0.84 + wn * 0.16
		s[i] = lp * 0.55
	return _pack_wav(s, true)

func _synth_crash() -> AudioStreamWAV:
	var n := int(RATE * 0.42)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	for i in range(n):
		var t := float(i) / float(RATE)
		var env := exp(-t * 9.5)
		var thud := sin(TAU * (92.0 - t * 110.0) * t) * 0.65
		var crunch := randf_range(-0.9, 0.9) * exp(-t * 14.0)
		lp = lp * 0.45 + (thud + crunch * 0.65) * 0.55
		s[i] = clampf(lp * env * 1.1, -0.95, 0.95)
	return _pack_wav(s, false)

func _synth_door() -> AudioStreamWAV:
	var n := int(RATE * 0.18)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in range(n):
		var t := float(i) / float(RATE)
		var env := exp(-t * 24.0)
		s[i] = (sin(TAU * 135.0 * t) * 0.6 + randf_range(-0.4, 0.4)) * env * 0.8
	return _pack_wav(s, false)

func _synth_horn(f1: float, f2: float, dur: float) -> AudioStreamWAV:
	var n := int(RATE * dur)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in range(n):
		var t := float(i) / float(RATE)
		var env := minf(1.0, t * 35.0) * minf(1.0, (dur - t) * 28.0)
		var v := sin(TAU * f1 * t) * 0.38 + sin(TAU * f2 * t) * 0.35 + sin(TAU * f1 * 2.0 * t) * 0.12
		s[i] = v * env * 0.75
	return _pack_wav(s, false)

func _synth_chime(freqs: Array, step_dur: float) -> AudioStreamWAV:
	var total := freqs.size() * step_dur + 0.15
	var n := int(RATE * total)
	var s := PackedFloat32Array()
	s.resize(n)
	for idx in range(freqs.size()):
		var f: float = float(freqs[idx])
		var start_i := int(idx * step_dur * RATE)
		var end_i := mini(n, start_i + int((step_dur + 0.12) * RATE))
		for i in range(start_i, end_i):
			var lt := float(i - start_i) / float(RATE)
			var env := minf(1.0, lt * 60.0) * exp(-lt * 8.0)
			s[i] = clampf(s[i] + sin(TAU * f * lt) * 0.45 * env, -0.9, 0.9)
	return _pack_wav(s, false)

func _synth_alarm() -> AudioStreamWAV:
	var n := int(RATE * 1.1)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in range(n):
		var t := float(i) / float(RATE)
		var pulse := 1.0 if fmod(t, 0.22) < 0.12 else 0.0
		s[i] = (sin(TAU * 920.0 * t) * 0.4 + sin(TAU * 1380.0 * t) * 0.25) * pulse * 0.75
	return _pack_wav(s, false)

func _synth_step() -> AudioStreamWAV:
	var n := int(RATE * 0.07)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in range(n):
		var t := float(i) / float(RATE)
		s[i] = randf_range(-0.6, 0.6) * exp(-t * 55.0) * 0.65
	return _pack_wav(s, false)

func _synth_taser() -> AudioStreamWAV:
	var n := int(RATE * 0.24)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in range(n):
		var t := float(i) / float(RATE)
		var buzz := sin(TAU * 180.0 * t) * sin(TAU * 1640.0 * t)
		var spark := randf_range(-0.5, 0.5)
		s[i] = clampf((buzz * 0.65 + spark * 0.35) * exp(-t * 6.0), -0.9, 0.9)
	return _pack_wav(s, false)

func _synth_glass() -> AudioStreamWAV:
	var n := int(RATE * 0.45)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in range(n):
		var t := float(i) / float(RATE)
		var shards := sin(TAU * 2850.0 * t) * 0.25 + sin(TAU * 4120.0 * t) * 0.20 + randf_range(-0.7, 0.7)
		s[i] = clampf(shards * exp(-t * 7.5), -0.95, 0.95)
	return _pack_wav(s, false)

func _synth_radio_techno() -> AudioStreamWAV:
	# 128 BPM Berlin Club Techno loop (1.875s = 4 beats)
	var beat := 60.0 / 128.0
	var dur := beat * 4.0
	var n := int(RATE * dur)
	var s := PackedFloat32Array()
	s.resize(n)
	var bass_notes := [55.0, 55.0, 65.41, 49.0]
	for i in range(n):
		var t := float(i) / float(RATE)
		var bt := fmod(t, beat)
		var bidx := mini(3, int(t / beat))
		# Punchy 4-on-the-floor Berlin kick
		var kick := sin(TAU * (120.0 * exp(-bt * 24.0) + 42.0) * bt) * exp(-bt * 11.0) * 0.55
		# Offbeat hi-hat
		var off := fmod(t + beat * 0.5, beat)
		var hat := randf_range(-0.22, 0.22) * exp(-off * 42.0)
		# Rolling dark acid bassline
		var bf: float = float(bass_notes[bidx])
		var bass := sin(TAU * bf * t) * 0.24 + sin(TAU * bf * 2.0 * t) * 0.10
		s[i] = clampf((kick + hat + bass) * 0.65, -0.9, 0.9)
	return _pack_wav(s, true)

func _synth_radio_lofi() -> AudioStreamWAV:
	# Warm Berlin Night Lo-Fi chord loop (3.2s)
	var dur := 3.2
	var n := int(RATE * dur)
	var s := PackedFloat32Array()
	s.resize(n)
	var chords := [[220.0, 261.63, 329.63], [174.61, 220.0, 261.63], [196.0, 246.94, 293.66], [164.81, 196.0, 246.94]]
	for i in range(n):
		var t := float(i) / float(RATE)
		var ci := mini(3, int(t / 0.8))
		var lt := fmod(t, 0.8)
		var env := minf(1.0, lt * 12.0) * exp(-lt * 1.4)
		var ch: Array = chords[ci]
		var pad := (sin(TAU * float(ch[0]) * t) + sin(TAU * float(ch[1]) * t) * 0.8 + sin(TAU * float(ch[2]) * t) * 0.7) * 0.16 * env
		var groove := sin(TAU * 55.0 * t) * exp(-fmod(t, 0.4) * 10.0) * 0.25
		s[i] = clampf((pad + groove) * 0.75, -0.85, 0.85)
	return _pack_wav(s, true)

func _synth_radio_synthwave() -> AudioStreamWAV:
	# 80s Night Drive Berlin Synthwave arpeggio loop (2.4s)
	var dur := 2.4
	var n := int(RATE * dur)
	var s := PackedFloat32Array()
	s.resize(n)
	var arp := [220.0, 261.63, 329.63, 392.0, 329.63, 261.63, 293.66, 349.23, 440.0, 349.23, 293.66, 261.63]
	for i in range(n):
		var t := float(i) / float(RATE)
		var step := mini(arp.size() - 1, int(t / 0.2))
		var lt := fmod(t, 0.2)
		var f: float = float(arp[step])
		var lead := (sin(TAU * f * t) * 0.30 + sin(TAU * f * 2.0 * t) * 0.12) * exp(-lt * 6.5)
		var bass := sin(TAU * (110.0 if t < 1.2 else 87.31) * t) * 0.26
		s[i] = clampf((lead + bass) * 0.72, -0.85, 0.85)
	return _pack_wav(s, true)

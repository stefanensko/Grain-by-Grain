extends Node
class_name FondoSandAudio

## Procedural granular sand audio synthesizer (no synthetic beeps).
## Generates dry sand scrape on scoop, glass-jar rain on pour, avalanche rustle,
## and soft crystalline quartz shimmer on gold / upgrade purchase.

var enabled: bool = true
var awake_intensity: float = 0.0

var _player: AudioStreamPlayer
var _playback: AudioStreamGeneratorPlayback
var _rng := RandomNumberGenerator.new()

# Synthesis state
var _lp1: float = 0.0
var _lp2: float = 0.0
var _scrape_env: float = 0.0
var _scrape_cutoff: float = 0.35
var _pour_env: float = 0.0
var _pour_timer: float = 0.0
var _chime_env: float = 0.0
var _chime_phase: float = 0.0
var _chime_freq: float = 1180.0
var _sample_rate: float = 22050.0


func _ready() -> void:
	_rng.randomize()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = _sample_rate
	gen.buffer_length = 0.12
	_player = AudioStreamPlayer.new()
	_player.stream = gen
	_player.volume_db = -4.0
	add_child(_player)
	_player.play()
	_playback = _player.get_stream_playback() as AudioStreamGeneratorPlayback


func play_scrape() -> void:
	if not enabled:
		return
	_scrape_env = minf(1.0, _scrape_env + _rng.randf_range(0.45, 0.72))
	_scrape_cutoff = _rng.randf_range(0.22, 0.48)


func play_pour(grain_count: int) -> void:
	if not enabled:
		return
	var dur := clampf(0.16 + log(float(maxi(1, grain_count))) * 0.09, 0.18, 0.75)
	_pour_timer = maxf(_pour_timer, dur)
	_pour_env = 0.85


func play_chime(is_gold: bool = false) -> void:
	if not enabled:
		return
	_chime_env = 0.45 if is_gold else 0.32
	_chime_freq = _rng.randf_range(1320.0, 1540.0) if is_gold else _rng.randf_range(760.0, 880.0)


func _process(delta: float) -> void:
	if _playback == null:
		return
	if not enabled:
		_scrape_env = 0.0
		_pour_timer = 0.0
		_pour_env = 0.0
		_chime_env = 0.0
		return

	if _pour_timer > 0.0:
		_pour_timer = maxf(0.0, _pour_timer - delta)
	else:
		_pour_env = maxf(0.0, _pour_env - delta * 4.5)

	var frames := _playback.get_frames_available()
	if frames <= 0:
		return
	var inv_sr := 1.0 / _sample_rate
	var rustle_gain := clampf(awake_intensity, 0.0, 1.0) * 0.22

	for _i in range(frames):
		var white := _rng.randf_range(-1.0, 1.0)
		# Two-pole band-shaped granular noise
		_lp1 += _scrape_cutoff * (white - _lp1)
		_lp2 += 0.14 * (_lp1 - _lp2)
		var band := _lp1 - _lp2

		var sig := 0.0
		# Dry sand scrape
		if _scrape_env > 0.002:
			sig += band * _scrape_env * 0.55
			_scrape_env *= 0.9991
		# Glass-jar rain (sparkly high-passed grain ticks)
		if _pour_env > 0.002:
			var tick := (white - _lp1) * (1.0 if absf(white) > 0.72 else 0.25)
			sig += tick * _pour_env * 0.45
		# Continuous avalanche rustle
		if rustle_gain > 0.002:
			sig += band * rustle_gain
		# Soft quartz shimmer (gold / purchase)
		if _chime_env > 0.002:
			_chime_phase += TAU * _chime_freq * inv_sr
			sig += sin(_chime_phase) * _chime_env * 0.28
			_chime_env *= 0.9994

		sig = clampf(sig, -0.85, 0.85)
		_playback.push_frame(Vector2(sig, sig))

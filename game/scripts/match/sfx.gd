extends Node
## All sounds are synthesised at start-up, so there are no audio files to license.
const RATE := 22050
var sounds := {}
var volume := 0.8
var _players: Array[AudioStreamPlayer] = []
var _next := 0

func _ready() -> void:
	for i in 4:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	sounds.bat = _make(0.14, func(t, n, lp): return (sin(t * 1900.0) * 0.6 + n * 0.5) * exp(-t * 45.0))
	sounds.bounce = _make(0.1, func(t, n, lp): return (sin(t * 700.0) * 0.5 + lp) * exp(-t * 60.0))
	sounds.wicket = _make(0.45, func(t, n, lp): return (sin(t * 3300.0) + sin(t * 4700.0) + n) * 0.33 * exp(-t * 11.0))
	sounds.click = _make(0.05, func(t, n, lp): return sin(t * 5000.0) * 0.4 * exp(-t * 90.0))
	sounds.crowd = _make(2.4, func(t, n, lp): return lp * 2.2 * sin(PI * t / 2.4) * (0.8 + 0.2 * sin(t * 17.0)))

func _make(seconds: float, f: Callable) -> AudioStreamWAV:
	var data := PackedByteArray()
	var count := int(seconds * RATE)
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	var low := 0.0
	for i in count:
		var n := rng.randf_range(-1.0, 1.0)
		low = lerpf(low, n, 0.12)
		data.encode_s16(i * 2, int(clampf(f.call(float(i) / RATE, n, low), -1.0, 1.0) * 30000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.data = data
	return s

func play(name: String) -> void:
	if volume <= 0.0:
		return
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = sounds[name]
	p.volume_db = linear_to_db(volume)
	p.play()

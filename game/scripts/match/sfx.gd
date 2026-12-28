extends Node
## All sounds are synthesised at start-up, so there are no audio files to license.
const RATE := 22050
var sounds := {}
var volume := 0.7
var muted := false:   # the pause menu's switch; lasts until the match ends
	set(value):
		muted = value
		_mix()
var crowd_volume := 0.7
var _bed: AudioStreamPlayer
var _players: Array[AudioStreamPlayer] = []
var _next := 0

func _ready() -> void:
	for i in 4:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_bed = AudioStreamPlayer.new()
	_bed.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_bed)
	_bed.stream = _murmur()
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
	if volume <= 0.0 or muted:
		return
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = sounds[name]
	p.volume_db = linear_to_db(volume)
	p.play()

## A looping crowd murmur: filtered noise whose tail is blended into its start.
func _murmur() -> AudioStreamWAV:
	var count := RATE * 4
	var fade := RATE / 2
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var raw := PackedFloat32Array()
	raw.resize(count + fade)
	var a := 0.0
	var b := 0.0
	for i in count + fade:
		a = lerpf(a, rng.randf_range(-1.0, 1.0), 0.09)
		b = lerpf(b, a, 0.25)
		raw[i] = b * (1.6 + 0.35 * sin(TAU * i / count * 3.0) + 0.2 * sin(TAU * i / count * 7.0))
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var v := raw[i]
		if i < fade:
			v = lerpf(raw[count + i], v, float(i) / fade)
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 22000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.data = data
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_end = count
	return s

var _in_match := false

func ambience(on: bool) -> void:
	_in_match = on
	_mix()

func set_crowd(level: float) -> void:
	crowd_volume = level
	_mix()

func _mix() -> void:
	if _bed == null:
		return
	if not _in_match or muted or crowd_volume <= 0.0:
		_bed.stop()
		return
	_bed.volume_db = linear_to_db(crowd_volume * 0.6)
	if not _bed.playing:
		_bed.play()

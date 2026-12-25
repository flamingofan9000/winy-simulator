extends Node
## Music crossfades, an adaptive tension layer, pooled effects and announcements.

signal subtitle_requested(text: String, duration: float)

const SFX_POOL: int = 12

var _music: Array[AudioStreamPlayer] = []
var _active: int = 0
var _layer: AudioStreamPlayer
var _ambience: AudioStreamPlayer
var _voice: AudioStreamPlayer
var _pool: Array[AudioStreamPlayer] = []
var _next: int = 0
var _cache: Dictionary = {}
var current_music: String = ""
var current_ambience: String = ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i: int in 2:
		_music.append(_make_player("Music"))
	_layer = _make_player("Music")
	_ambience = _make_player("Ambience")
	_voice = _make_player("Dialogue")
	for i: int in SFX_POOL:
		_pool.append(_make_player("SFX"))


func _make_player(bus: String) -> AudioStreamPlayer:
	var player: AudioStreamPlayer = AudioStreamPlayer.new()
	player.bus = bus
	add_child(player)
	return player


func stream(path: String, loop: bool) -> AudioStreamWAV:
	var key: String = path + str(loop)
	if _cache.has(key):
		return _cache[key]
	if not ResourceLoader.exists(path):
		return null
	var wav: AudioStreamWAV = (load(path) as AudioStreamWAV).duplicate() as AudioStreamWAV
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(wav.get_length() * wav.mix_rate)
	_cache[key] = wav
	return wav


func play_music(track: String, fade: float = 1.0) -> void:
	if track == current_music:
		return
	current_music = track
	var old: AudioStreamPlayer = _music[_active]
	_active = 1 - _active
	var fresh: AudioStreamPlayer = _music[_active]
	if old.playing:
		var out: Tween = create_tween()
		out.tween_property(old, "volume_db", -60.0, fade)
		out.tween_callback(old.stop)
	if track.is_empty():
		return
	fresh.stream = stream("res://assets/music/%s.wav" % track, true)
	fresh.volume_db = -40.0
	fresh.play()
	create_tween().tween_property(fresh, "volume_db", 0.0, fade)


## Layer that fades in over the current track as a day grows more unstable.
func set_tension(amount: float) -> void:
	if amount <= 0.01:
		_layer.stop()
		return
	if not _layer.playing:
		_layer.stream = stream("res://assets/music/tension.wav", true)
		_layer.play()
	_layer.volume_db = linear_to_db(clampf(amount, 0.01, 1.0))


func play_ambience(track: String) -> void:
	if track == current_ambience:
		return
	current_ambience = track
	_ambience.stop()
	if not track.is_empty():
		_ambience.stream = stream("res://assets/audio/%s.wav" % track, true)
		_ambience.play()


func sfx(sound: String, pitch: float = 1.0, volume_db: float = 0.0) -> void:
	var wav: AudioStreamWAV = stream("res://assets/audio/%s.wav" % sound, false)
	if wav == null:
		return
	var player: AudioStreamPlayer = _pool[_next]
	_next = (_next + 1) % _pool.size()
	player.stream = wav
	player.pitch_scale = pitch
	player.volume_db = volume_db
	player.play()


func blip(pitch: float) -> void:
	_voice.stream = stream("res://assets/audio/blip.wav", false)
	_voice.pitch_scale = pitch * randf_range(0.92, 1.08)
	_voice.play()


## Spoken line: a tone on the Dialogue bus plus an optional subtitle.
func announce(text: String, pitch: float = 1.0, duration: float = 4.0) -> void:
	_voice.stream = stream("res://assets/audio/announce.wav", false)
	_voice.pitch_scale = pitch
	_voice.play()
	subtitle_requested.emit(text, duration)


func stop_all() -> void:
	current_music = ""
	current_ambience = ""
	for player: AudioStreamPlayer in _music:
		player.stop()
	_layer.stop()
	_ambience.stop()
	_voice.stop()
	for player: AudioStreamPlayer in _pool:
		player.stop()

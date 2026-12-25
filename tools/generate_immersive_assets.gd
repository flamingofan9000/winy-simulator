extends SceneTree
## Synthesises the sounds Immersive mode adds. Nothing is downloaded.
## Run: godot --headless --path . -s res://tools/generate_immersive_assets.gd

const RATE: int = 22050


func _initialize() -> void:
	_elevator_loop()
	print("IMMERSIVE_ASSETS_OK")
	quit()


## Eight bars of polite, slightly too cheerful lift music.
func _elevator_loop() -> void:
	var beat: float = 0.42
	var chords: Array = [[60, 64, 67, 71], [57, 60, 64, 67], [62, 65, 69, 72], [55, 59, 62, 65]]
	var melody: Array = [76, 74, 72, 71, 72, 76, 79, 77, 74, 72, 71, 67, 69, 71, 74, 72]
	var total: int = int(RATE * beat * 32)
	var buffer: PackedFloat32Array = []
	buffer.resize(total)
	for bar: int in 8:
		var chord: Array = chords[bar % 4]
		for step: int in 4:
			var start: float = (bar * 4 + step) * beat
			_note(buffer, start, beat * 0.9, int(chord[0]) - 12 if step % 2 == 0 else int(chord[2]) - 12, 0.16)
			for i: int in range(1, 4):
				if step % 2 == 1:
					_note(buffer, start, beat * 0.5, int(chord[i]), 0.06)
			if step % 2 == 0:
				_note(buffer, start, beat * 1.8, int(melody[(bar * 2 + step / 2) % melody.size()]), 0.11)
	var bytes: PackedByteArray = []
	bytes.resize(total * 2)
	for i: int in total:
		bytes.encode_s16(i * 2, int(clampf(buffer[i], -1.0, 1.0) * 30000.0))
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = bytes
	wav.save_to_wav("res://assets/music/elevator.wav")


func _note(buffer: PackedFloat32Array, start: float, length: float, midi: int, volume: float) -> void:
	var hz: float = 440.0 * pow(2.0, (midi - 69) / 12.0)
	var first: int = int(start * RATE)
	var count: int = int(length * RATE)
	for i: int in count:
		var index: int = first + i
		if index >= buffer.size():
			return
		var t: float = float(i) / RATE
		var envelope: float = minf(1.0, t * 40.0) * exp(-t * 2.2) * minf(1.0, (count - i) / 400.0)
		buffer[index] += (sin(TAU * hz * t) + 0.3 * sin(TAU * hz * 2.0 * t)) * volume * envelope

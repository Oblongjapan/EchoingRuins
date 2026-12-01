@tool
class_name RecordingTick
extends RefCounted
## The generated tick of the recording clock.

const SAMPLE_RATE := 22050

static func make(frequency: float) -> AudioStreamWAV:
	var sample_count := int(SAMPLE_RATE * 0.05)
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	for i in sample_count:
		var t := float(i) / SAMPLE_RATE
		var envelope := exp(-t * 90.0)
		var sample := (sin(TAU * frequency * t) * 0.6 + randf_range(-0.3, 0.3)) * envelope
		data.encode_s16(i * 2, int(clampf(sample, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = false
	stream.data = data
	return stream

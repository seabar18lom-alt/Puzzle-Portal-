class_name SfxPlayer
extends Node
## 효과음 — 외부 사운드 파일 없이 코드로 만든 짧은 톤을 SFX 버스로 재생한다.
## (CC0 파일을 받아 쓰지 않아도 되고, 저장소 용량도 늘지 않는다)
##
## 설정의 "효과음" 볼륨은 AudioServer의 SFX 버스에 적용된다.

const RATE := 22050

var streams: Dictionary = {}
var players: Array[AudioStreamPlayer] = []
var last_played := ""
var _next := 0


func _ready() -> void:
	_ensure_bus()
	streams["jump"] = _sweep(360.0, 720.0, 0.14, 0.32)
	streams["land"] = _sweep(220.0, 140.0, 0.09, 0.22)
	streams["portal"] = _sweep(880.0, 260.0, 0.34, 0.38)
	streams["plate"] = _sweep(1180.0, 1180.0, 0.05, 0.25)
	streams["gate"] = _sweep(160.0, 250.0, 0.22, 0.34)
	streams["checkpoint"] = _sequence([660.0, 990.0], 0.11, 0.3)
	streams["fall"] = _sweep(420.0, 90.0, 0.4, 0.32)
	streams["win"] = _sequence([523.0, 659.0, 784.0, 1046.0], 0.13, 0.34)
	streams["ui"] = _sweep(760.0, 760.0, 0.045, 0.18)
	for i in 6:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		players.append(p)


func _ensure_bus() -> void:
	if AudioServer.get_bus_index("SFX") < 0:
		AudioServer.add_bus()
		var idx := AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, "SFX")
		AudioServer.set_bus_send(idx, "Master")


func has(name: String) -> bool:
	return streams.has(name)


func play(name: String) -> void:
	last_played = name
	if not streams.has(name) or players.is_empty():
		return
	var p: AudioStreamPlayer = players[_next % players.size()]
	_next += 1
	p.stream = streams[name]
	p.play()


static func _sweep(f0: float, f1: float, dur: float, vol: float) -> AudioStreamWAV:
	var count := int(RATE * dur)
	var data := PackedByteArray()
	data.resize(count * 2)
	var phase := 0.0
	for i in count:
		var k := float(i) / float(count)
		var f := lerpf(f0, f1, k)
		phase += TAU * f / float(RATE)
		var env := (1.0 - k) * minf(1.0, k * 24.0)
		var s := sin(phase) * vol * env
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32767.0))
	return _wav(data)


static func _sequence(freqs: Array, dur: float, vol: float) -> AudioStreamWAV:
	var per := int(RATE * dur)
	var count := per * freqs.size()
	var data := PackedByteArray()
	data.resize(count * 2)
	var idx := 0
	for f in freqs:
		for i in per:
			var k := float(i) / float(per)
			var env := (1.0 - k) * minf(1.0, k * 20.0)
			var s := sin(TAU * float(f) * float(i) / float(RATE)) * vol * env
			data.encode_s16(idx * 2, int(clampf(s, -1.0, 1.0) * 32767.0))
			idx += 1
	return _wav(data)


static func _wav(data: PackedByteArray) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w

class_name SfxPlayer
extends Node
## 효과음 + 배경음 — 외부 사운드 파일 없이 코드로 만든 톤을 SFX / BGM 버스로 재생한다.
## (CC0 파일을 받아 쓰지 않아도 되고, 저장소 용량도 늘지 않는다)
##
## 설정의 "효과음" 볼륨은 SFX 버스, "배경음" 볼륨은 BGM 버스에 적용된다.

const RATE := 22050
const BGM_SECONDS := 8.0

var streams: Dictionary = {}
var players: Array[AudioStreamPlayer] = []
var last_played := ""
var _next := 0
var bgm_player: AudioStreamPlayer
var bgm_stream: AudioStreamWAV


func _ready() -> void:
	_ensure_bus("SFX")
	_ensure_bus("BGM")
	streams["jump"] = _sweep(360.0, 720.0, 0.14, 0.32)
	streams["land"] = _sweep(220.0, 140.0, 0.09, 0.22)
	streams["portal"] = _sweep(880.0, 260.0, 0.34, 0.38)
	streams["plate"] = _sweep(1180.0, 1180.0, 0.05, 0.25)
	streams["gate"] = _sweep(160.0, 250.0, 0.22, 0.34)
	streams["checkpoint"] = _sequence([660.0, 990.0], 0.11, 0.3)
	streams["fall"] = _sweep(420.0, 90.0, 0.4, 0.32)
	streams["win"] = _sequence([523.0, 659.0, 784.0, 1046.0], 0.13, 0.34)
	streams["ui"] = _sweep(760.0, 760.0, 0.045, 0.18)
	streams["seal"] = _sequence([740.0, 1110.0, 1480.0], 0.085, 0.26)
	streams["erase"] = _sweep(520.0, 300.0, 0.16, 0.22)
	for i in 6:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		players.append(p)
	_build_bgm()


func _ensure_bus(bus_name: String) -> int:
	if AudioServer.get_bus_index(bus_name) >= 0:
		return AudioServer.get_bus_index(bus_name)
	AudioServer.add_bus()
	var idx := AudioServer.bus_count - 1
	AudioServer.set_bus_name(idx, bus_name)
	AudioServer.set_bus_send(idx, "Master")
	return idx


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


# ── 배경음 ──────────────────────────────────────────────────────────
## 8초 앰비언트 루프. 낮은 패드 + 느린 아르페지오. 주파수를 1/8Hz 배수로 맞춰
## 반복 지점에서 위상이 정확히 이어지게 한다 (딱 끊기는 소리 없음).
func _build_bgm() -> void:
	bgm_stream = _ambient(BGM_SECONDS)
	bgm_player = AudioStreamPlayer.new()
	bgm_player.bus = "BGM"
	bgm_player.stream = bgm_stream
	add_child(bgm_player)


func start_bgm() -> bool:
	if bgm_player == null:
		return false
	if not bgm_player.playing:
		bgm_player.play()
	return bgm_player.playing


func stop_bgm() -> void:
	if bgm_player != null and bgm_player.playing:
		bgm_player.stop()


func bgm_playing() -> bool:
	return bgm_player != null and bgm_player.playing


static func _q(f: float) -> float:
	# 8초 루프에 정수 사이클이 들어가도록 1/8Hz 단위로 맞춤
	return roundf(f * BGM_SECONDS) / BGM_SECONDS


static func _ambient(seconds: float) -> AudioStreamWAV:
	var count := int(RATE * seconds)
	var data := PackedByteArray()
	data.resize(count * 2)
	# 패드: 낮은 근음 + 5도 + 옥타브
	var pad := [_q(110.0), _q(164.75), _q(220.0), _q(55.0)]
	var pad_amp := [0.055, 0.040, 0.030, 0.045]
	# 아르페지오: 0.5초 간격 16음
	var notes := [330.0, 293.66, 261.63, 220.0, 196.0, 220.0, 261.63, 293.66,
		349.23, 293.66, 261.63, 220.0, 196.0, 174.61, 196.0, 220.0]
	var step := 0.5
	for i in count:
		var t := float(i) / float(RATE)
		var s := 0.0
		var breath := 0.72 + 0.28 * sin(TAU * t / seconds)
		for k in pad.size():
			s += sin(TAU * float(pad[k]) * t) * float(pad_amp[k]) * breath
		var ni := int(t / step) % notes.size()
		var local := fmod(t, step)
		var env := minf(1.0, local * 60.0) * exp(-local * 5.0)
		s += sin(TAU * _q(float(notes[ni])) * t) * 0.05 * env
		# 아주 옅은 공기 소리 (저역 잡음)
		s += (sin(TAU * 3.0 * t) * 0.5 + sin(TAU * 5.0 * t) * 0.3) * 0.006 * breath
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32767.0))
	var w := _wav(data)
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = count
	return w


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

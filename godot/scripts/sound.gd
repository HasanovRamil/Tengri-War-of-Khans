extends Node
## Autoload "Sfx": effects, the background music and the soldiers' "ready for orders".
## Files: res://audio (made by scripts/make-godot-sounds.py; the battle sounds are the app's).
## Three switches, saved in user://settings.cfg: effects, music, voice. The voice uses the
## device's own speech engine in the chosen language (no recordings), when it has one.

signal changed

const SETTINGS := "user://settings.cfg"
const POOL := 8
const NAMES := ["anchor", "arrow1", "arrow2", "build", "capture", "catapult", "click", "defeat", "elephant", "horse", "levelup", "naval", "research", "step", "sword1", "sword2", "turn", "victory"]
const READY := {
	"az": ["Əmrə hazırıq!", "az"],
	"tr": ["Emrinize hazırız!", "tr"],
	"en": ["Ready for orders!", "en"],
	"ru": ["Готовы к приказу!", "ru"],
}

var sfx := true
var music := true
var voice := true
var _streams := {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _music: AudioStreamPlayer
var _last := {} ## name -> msec, so a burst of the same sound plays once
var _last_voice := 0
var _voice_cache := {} ## language -> voice ids (asked once: some systems have no speech engine)


func _ready() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS) == OK:
		sfx = cfg.get_value("sound", "sfx", true)
		music = cfg.get_value("sound", "music", true)
		voice = cfg.get_value("sound", "voice", true)
	for n in NAMES:
		var path := "res://audio/%s.mp3" % n
		if ResourceLoader.exists(path):
			_streams[n] = load(path)
	for i in POOL:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_music = AudioStreamPlayer.new()
	_music.volume_db = -9.0
	add_child(_music)
	if ResourceLoader.exists("res://audio/music.ogg"):
		var m: AudioStream = load("res://audio/music.ogg")
		if m is AudioStreamOggVorbis:
			m.loop = true
		_music.stream = m
	_apply_music()


func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	cfg.set_value("sound", "sfx", sfx)
	cfg.set_value("sound", "music", music)
	cfg.set_value("sound", "voice", voice)
	cfg.save(SETTINGS)
	changed.emit()


func set_option(key: String, on: bool) -> void:
	set(key, on)
	if key == "music":
		_apply_music()
	if key == "voice" and not on and DisplayServer.tts_is_speaking():
		DisplayServer.tts_stop()
	_save()


## One switch for everything (the 🔊 button in the game)
func all_on() -> bool:
	return sfx or music or voice


func set_all(on: bool) -> void:
	sfx = on
	music = on
	voice = on
	_apply_music()
	if not on and DisplayServer.tts_is_speaking():
		DisplayServer.tts_stop()
	_save()


func _apply_music() -> void:
	if _music == null or _music.stream == null:
		return
	if music and not _music.playing:
		_music.play()
	elif not music and _music.playing:
		_music.stop()


## Play an effect (volume 0..1). The same sound twice within 60 ms plays once.
func play(name: String, volume := 1.0, pitch_jitter := 0.0) -> void:
	if not sfx or not _streams.has(name):
		return
	var now := Time.get_ticks_msec()
	if now - int(_last.get(name, -1000)) < 60:
		return
	_last[name] = now
	var p := _players[_next]
	_next = (_next + 1) % POOL
	p.stream = _streams[name]
	p.volume_db = linear_to_db(clampf(volume, 0.01, 1.0))
	p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	p.play()


func click() -> void:
	play("click", 0.5, 0.05)


## The fighting sound for a unit: blades, hooves, a trumpeting elephant, arrows, cannon at sea or the siege engine
func attack(type: String, rng: int, volume := 1.0) -> void:
	if type == "catapult":
		play("catapult", volume)
	elif Rules.is_naval(type):
		play("naval", volume)
	elif type == "elephant":
		play("elephant", volume)
	elif rng >= 2:
		play("arrow1" if randf() < 0.5 else "arrow2", volume)
	elif Rules.cavalry().has(type):
		play("horse", volume)
	else:
		play("sword1" if randf() < 0.5 else "sword2", volume)


## The sound of what happened (a replay step, an order of ours)
func event(e: Dictionary, s: Dictionary, volume := 1.0) -> void:
	match e.kind:
		"attack":
			var u = s.units.get(e.get("unitId", ""))
			if u != null:
				attack(u.type, int(Rules.unit_stats(s, u).get("range", 1)), volume)
			else:
				play("sword1", volume)
		"raid":
			play("catapult" if e.get("destroyed") else "sword2", volume * 0.8)
		"move":
			var u = s.units.get(e.get("unitId", ""))
			if u != null and Rules.cavalry().has(u.type):
				play("horse", volume * 0.35)
			elif u != null and Rules.is_naval(u.type):
				pass
			else:
				play("step", volume * 0.5, 0.08)
		"build", "upgrade", "repair", "demolish", "clearForest":
			play("build", volume * 0.7)
		"levelUp":
			play("levelup", volume * 0.8)
		"research":
			play("research", volume * 0.7)
		"capture":
			play("capture", volume)
		"commander", "train":
			play("step", volume * 0.4)


## A soldier answers when you pick him (not more often than every 1.2 s)
func say_ready() -> void:
	if not voice:
		return
	var now := Time.get_ticks_msec()
	if now - _last_voice < 1200:
		return
	_last_voice = now
	var line: Array = READY.get(I18n.lang, READY.en)
	var voices := _voices(line[1])
	# few devices have an Azerbaijani voice: a Turkish one reads it closely enough
	if voices.is_empty() and line[1] == "az":
		line = ["Emre hazırık!", "tr"]
		voices = _voices("tr")
	if voices.is_empty():
		return
	DisplayServer.tts_stop()
	DisplayServer.tts_speak(line[0], voices[0], 80, 0.85, 1.0)


func _voices(lang: String) -> PackedStringArray:
	if not _voice_cache.has(lang):
		var ok := DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH)
		_voice_cache[lang] = DisplayServer.tts_get_voices_for_language(lang) if ok else PackedStringArray()
	return _voice_cache[lang]

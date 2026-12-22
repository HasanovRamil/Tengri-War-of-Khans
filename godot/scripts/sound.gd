extends Node
## Autoload "Sfx": effects, the background music and the soldiers' "ready for orders".
## Files: res://audio (made by scripts/make-godot-sounds.py; the battle sounds are the app's).
## Three switches and three levels (0..1), saved in user://settings.cfg: effects, music, voice. The voice uses the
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
	"es": ["¡Listos para tus órdenes!", "es"],
	"pt": ["Prontos para suas ordens!", "pt"],
	"de": ["Bereit für deine Befehle!", "de"],
	"fr": ["Prêts à recevoir vos ordres !", "fr"],
	"id": ["Siap menerima perintah!", "id"],
	"zh": ["随时听候命令！", "zh"],
	"ja": ["命令をどうぞ！", "ja"],
	"ko": ["명령을 내려 주십시오!", "ko"],
}

var sfx := true
var music := true
var voice := true
## how loud each part plays, 0..1 (the sliders of the settings); a switch keeps its level
var sfx_vol := 1.0
var music_vol := 0.8
var voice_vol := 0.8
const MUSIC_DB := -9.0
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
		sfx_vol = clampf(float(cfg.get_value("sound", "sfx_vol", sfx_vol)), 0.0, 1.0)
		music_vol = clampf(float(cfg.get_value("sound", "music_vol", music_vol)), 0.0, 1.0)
		voice_vol = clampf(float(cfg.get_value("sound", "voice_vol", voice_vol)), 0.0, 1.0)
	for n in NAMES:
		var path := "res://audio/%s.mp3" % n
		if ResourceLoader.exists(path):
			_streams[n] = load(path)
	for i in POOL:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_music = AudioStreamPlayer.new()
	_music.volume_db = _music_db()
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
	cfg.set_value("sound", "sfx_vol", sfx_vol)
	cfg.set_value("sound", "music_vol", music_vol)
	cfg.set_value("sound", "voice_vol", voice_vol)
	cfg.save(SETTINGS)
	changed.emit()


func set_option(key: String, on: bool) -> void:
	set(key, on)
	# switched on at level 0: give it back a level that can be heard
	if on and level(key) <= 0.0:
		set(key + "_vol", 0.8)
		if key == "music" and _music != null:
			_music.volume_db = _music_db()
	if key == "music":
		_apply_music()
	if key == "voice" and not on and has_voice() and DisplayServer.tts_is_speaking():
		DisplayServer.tts_stop()
	_save()


## The level of one part ("sfx", "music", "voice"), 0..1
func level(key: String) -> float:
	return float(get(key + "_vol"))


## Set the level of one part. The music follows at once; `save` false while a slider is dragged
## (it is saved when the finger lets go). A level above zero switches the part on, zero switches it off.
func set_level(key: String, v: float, save := true) -> void:
	v = clampf(v, 0.0, 1.0)
	set(key + "_vol", v)
	if v > 0.0 and not bool(get(key)):
		set(key, true)
	elif v <= 0.0 and bool(get(key)):
		set(key, false)
	if key == "music":
		if _music != null:
			_music.volume_db = _music_db()
		_apply_music()
	if save:
		_save()


func _music_db() -> float:
	return MUSIC_DB + linear_to_db(maxf(music_vol, 0.001))


## One switch for everything (the 🔊 button in the game)
func all_on() -> bool:
	return sfx or music or voice


func set_all(on: bool) -> void:
	sfx = on
	music = on
	voice = on
	if on:
		for k in ["sfx", "music", "voice"]:
			if level(k) <= 0.0:
				set(k + "_vol", 0.8)
		if _music != null:
			_music.volume_db = _music_db()
	_apply_music()
	if not on and has_voice() and DisplayServer.tts_is_speaking():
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
	if not sfx or sfx_vol <= 0.0 or not _streams.has(name):
		return
	var now := Time.get_ticks_msec()
	if now - int(_last.get(name, -1000)) < 60:
		return
	_last[name] = now
	var p := _players[_next]
	_next = (_next + 1) % POOL
	p.stream = _streams[name]
	p.volume_db = linear_to_db(clampf(volume * sfx_vol, 0.001, 1.0))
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


## The spoken answer needs the device's speech engine. Not on Windows: Godot's driver there frees a finished phrase on
## Windows' own thread with no lock, and a new phrase (a tap on another soldier) at that moment frees the same one
## again on ours: the game closed without a word. (platform/windows/tts_driver_onecore.cpp, _dispose_current)
static func has_voice() -> bool:
	return OS.get_name() != "Windows" and DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH)


## A soldier answers when you pick him (not more often than every 1.2 s)
func say_ready() -> void:
	if not voice or voice_vol <= 0.0 or not has_voice():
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
	DisplayServer.tts_speak(line[0], voices[0], roundi(100.0 * voice_vol), 0.85, 1.0)


func _voices(lang: String) -> PackedStringArray:
	if not _voice_cache.has(lang):
		_voice_cache[lang] = DisplayServer.tts_get_voices_for_language(lang) if has_voice() else PackedStringArray()
	return _voice_cache[lang]

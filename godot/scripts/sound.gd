extends Node
## Autoload "Sfx": effects, the background music and the soldiers' "ready for orders".
## Files: res://audio, made with ElevenLabs (scripts/split-elevenlabs-sounds.py cuts the sheet; godot/README.md).
## Three switches and three levels (0..1), saved in user://settings.cfg: effects, music, voice. The voice uses the
## device's own speech engine in the chosen language (no recordings), when it has one.

signal changed

const SETTINGS := "user://settings.cfg"
const POOL := 12
const NAMES := ["anchor", "arrow1", "arrow2", "build", "camel", "cannon", "capture", "catapult", "click", "defeat", "elephant", "elephant_move", "horse", "horse_move", "levelup", "musket", "naval", "raid", "research", "ship_move", "step", "sword1", "sword2", "train", "turn", "victory"]
## A sound that has no file yet plays its older neighbour
const FALLBACK := {"cannon": "naval", "musket": "arrow1", "camel": "horse", "horse_move": "horse", "elephant_move": "step", "raid": "catapult", "train": "step"}
## States whose siege engine is painted as a cannon (the others: a catapult until they know gunpowder)
const CANNON_CIVS := ["ottoman", "safavid", "mughal", "afshar"]
const CANNONS := ["horseArtillery", "regimentalGun", "zamburak"]
const CAMELS := ["zamburak", "fireCamel", "camelArcher", "desertCamel", "royal_timurid_xelil_sultan", "royal_persia_kserks", "royal_mali_mansa_musa"]
## Shooters with a firearm: by the figure they are drawn with (units.json "looks"), and rulers' own ones drawn as archers
const GUN_LOOKS := ["janissary", "teppo", "guard", "grenadier"]
const GUNS := ["royal_ottoman_yavuz_sultan_selim", "royal_safavid_sah_tehmasib", "royal_mughal_ovrengzib", "royal_france_iv_henri", "royal_prussia_boyuk_kurfurst_fridrix_vilhelm", "royal_russia_iv_ivan", "royal_japan_oda_nobunaqa", "royal_spain_ii_filipp", "royal_afshar_adil_sah", "royal_hungary_boyuk_layos", "royal_portugal_ii_juan"]
## Marches are heard often: quieter than fights
const MOVE_VOLUME := {"ship_move": 0.6, "elephant_move": 0.6, "camel": 0.35, "horse_move": 0.45, "step": 0.5}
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
	if not _streams.has(name):
		name = FALLBACK.get(name, "")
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


## The figure a unit is drawn with ("elephant", "catapult", "teppo"…): its own, or the one in units.json "looks"
static func _look(type: String) -> String:
	var l = Data.units.get("looks", {}).get(type)
	return l if l is String else type


static func _is_camel(type: String) -> bool:
	return CAMELS.has(type) or CAMELS.has(String(Data.units.get("baseOf", {}).get(type, "")))


## Which fighting sound a unit makes: cannon at sea, siege engine or gun, elephant, camel, musket, arrows, hooves or blades
static func attack_name(type: String, rng: int, civ := "", techs: Array = []) -> String:
	var look := _look(type)
	if Rules.is_naval(type):
		return "naval"
	if CANNONS.has(type):
		return "cannon"
	if type == "catapult":
		return "cannon" if CANNON_CIVS.has(civ) or techs.has("gunpowder") else "catapult"
	if look == "catapult":
		return "catapult"
	if look == "elephant":
		return "elephant"
	if rng >= 2:
		if GUNS.has(type) or GUN_LOOKS.has(look):
			return "musket"
		return "arrow"
	if _is_camel(type):
		return "camel"
	if Rules.cavalry().has(type):
		return "horse"
	return "sword"


## Which sound a unit makes on the move: waves and timber, heavy feet, a camel, hooves or marching
static func move_name(type: String) -> String:
	if Rules.is_naval(type):
		return "ship_move"
	if _look(type) == "elephant":
		return "elephant_move"
	if _is_camel(type):
		return "camel"
	if Rules.cavalry().has(type):
		return "horse_move"
	return "step"


func attack(type: String, rng: int, volume := 1.0, civ := "", techs: Array = []) -> void:
	var n := attack_name(type, rng, civ, techs)
	if n == "arrow" or n == "sword":
		n += "1" if randf() < 0.5 else "2"
	play(n, volume, 0.04)


## The sound of what happened (a replay step, an order of ours)
func event(e: Dictionary, s: Dictionary, volume := 1.0) -> void:
	match e.kind:
		"attack":
			var u = s.units.get(e.get("unitId", ""))
			if u != null:
				var owner: Dictionary = Rules.player(s, u.owner)
				attack(u.type, int(Rules.unit_stats(s, u).get("range", 1)), volume, String(owner.get("civId", "")), owner.get("techs", []))
			else:
				play("sword1", volume)
		"raid":
			play("raid" if e.get("destroyed") else "sword2", volume * 0.8)
		"move":
			var u = s.units.get(e.get("unitId", ""))
			var n: String = move_name(u.type) if u != null else "step"
			play(n, volume * float(MOVE_VOLUME.get(n, 0.5)), 0.08)
		"embark", "disembark":
			play("step", volume * 0.5, 0.08)
		"build", "upgrade", "repair", "demolish", "clearForest":
			play("build", volume * 0.7)
		"levelUp":
			play("levelup", volume * 0.8)
		"research":
			play("research", volume * 0.7)
		"capture":
			play("capture", volume)
		"train":
			var u = s.units.get(e.get("unitId", ""))
			if u != null and Rules.is_naval(u.type):
				play("anchor", volume * 0.6)
			else:
				play("train", volume * 0.5)
		"commander":
			play("train", volume * 0.6)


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

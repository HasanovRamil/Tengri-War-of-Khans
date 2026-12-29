class_name LedgerScreen
extends Control
## The Qut history (mock-up 16): every Qut earned and spent, newest first, by day (Bu gün, Dünən, the date),
## with the balance at the top; all / earned / spent. GET /api/wallet/ledger (the server's ledger, server/economy.ts).

const Tg := preload("res://scripts/ui/tg.gd")
const RED := Color("ffa08c")

static var return_to_scene := "profile"

var _u := 1.0
var _wide := false
var rows: Array = []
var loaded := false
var error := ""
var filter := "all"
var _more := false
var _busy := false

## the ledger's kinds (server/index.ts econTx and walletAction) -> the line and the picture
const KINDS := {
	"wallet:daily": ["Gündəlik zəncir", "tg_i_flame"],
	"wallet:restore": ["Zənciri bərpa etdin", "tg_i_flame"],
	"wallet:starter": ["Başlanğıc hədiyyəsi", "tg_i_chest"],
	"wallet:level": ["Səviyyə mükafatı", "tg_i_star"],
	"wallet:mission": ["Günlük tapşırıq", "tg_i_swords"],
	"wallet:crate": ["Sandıq açdın", "tg_i_chest"],
	"wallet:chest": ["Sandıq açdın", "tg_i_chest"],
	"wallet:weekly": ["Həftəlik sandıq açdın", "tg_i_chest"],
	"wallet:ruler": ["Hökmdar aldın", "tg_i_helmet"],
	"wallet:rotation": ["Hökmdar aldın", "tg_i_helmet"],
	"wallet:complete": ["Kolleksiya tamamlandı", "tg_i_helmet"],
	"video": ["Video izlədin", "tg_i_video"],
	"online": ["Onlayn oyun", "tg_i_people"],
	"leaderboard": ["Həftəlik liderlik mükafatı", "tg_i_trophy"],
	"itch": ["Qut paketi alındı", "tg_i_coin"],
	"play": ["Qut paketi alındı", "tg_i_coin"],
	"refund": ["Geri qaytarma", "tg_i_coin"],
	"mail": ["Məktub mükafatı", "tg_i_mail"],
	"admin:gift": ["Hədiyyə", "tg_i_coin"],
	"admin:refund": ["Geri qaytarma", "tg_i_coin"],
	"admin:revoke": ["Geri alındı", "tg_i_coin"],
	"game": ["Oyun", "tg_i_swords"],
	"invite": ["Dəvət hədiyyəsi", "tg_i_people"],
}


func _ready() -> void:
	Data.ensure()
	theme = UiKit.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	set_meta("keep_scroll", true)
	if not Net.logged_in():
		App.go.call_deferred("account")
		return
	Store.wallet_changed.connect(func():
		if is_inside_tree():
			_build())
	_build()
	resized.connect(_build)
	_load()


func _back() -> void:
	var to := return_to_scene
	return_to_scene = "profile"
	App.go(to)


func _load(before := 0) -> void:
	_busy = true
	var r: Dictionary = await Net.call_api("GET", "/api/wallet/ledger?limit=100" + ("&before=%d" % before if before > 0 else ""))
	_busy = false
	if not is_inside_tree() or (before == 0 and loaded):
		return
	loaded = true
	if r.ok and r.data is Dictionary:
		var got: Array = r.data.get("rows", [])
		rows.append_array(got)
		_more = got.size() >= 100
		error = ""
	else:
		error = I18n.t("Serverə qoşulmaq olmadı. İnterneti yoxla və bir az sonra yenidən cəhd et.")
	_build()


static func kind_of(kind: String) -> Array:
	if KINDS.has(kind):
		return KINDS[kind]
	var head := kind.get_slice(":", 0)
	if KINDS.has(head):
		return KINDS[head]
	return [kind, "tg_i_coin"]


## "Bu gün", "Dünən" or "17 Dekabr" in Baku time
static func day_head(at_ms: float) -> String:
	var t := int(at_ms / 1000.0) + 4 * 3600
	var now := int(Time.get_unix_time_from_system()) + 4 * 3600
	var d := t / 86400
	var today := now / 86400
	if d == today:
		return I18n.t("Bu gün")
	if d == today - 1:
		return I18n.t("Dünən")
	var dt := Time.get_datetime_dict_from_unix_time(t)
	var months := ["Yanvar", "Fevral", "Mart", "Aprel", "May", "İyun", "İyul", "Avqust", "Sentyabr", "Oktyabr", "Noyabr", "Dekabr"]
	return "%d %s %d" % [int(dt.day), I18n.t(months[int(dt.month) - 1]), int(dt.year)]


func _build() -> void:
	var parts := Tg.page(self, I18n.t("Qut tarixçəsi"), _back, {"bar": false, "page": "ledger", "tabs": [["all", "Hamısı"], ["in", "Qazanılan"], ["out", "Xərclənən"]],
		"tab": filter, "on_tab": func(id: String): filter = id; _build()})
	_u = parts.u
	_wide = parts.wide
	var u := _u
	var body: VBoxContainer = parts.body
	if not loaded or error != "":
		body.add_child(Tg.mid(error if error != "" else I18n.t("Yüklənir…"), 17.0, u, RED if error != "" else Tg.MUTED))
		return
	var shown := rows.filter(func(x): return int(x.delta) != 0 and (filter == "all" or (filter == "in" and int(x.delta) > 0) or (filter == "out" and int(x.delta) < 0)))
	var v := Tg.col(u, 4.0)
	v.name = "List"
	body.add_child(v)
	var last := ""
	for x in shown:
		var head := day_head(float(x.at))
		if head != last:
			last = head
			v.add_child(Tg.para(head, 19.0, u, Tg.TEXT, true, Tg.TITLE))
		v.add_child(_row(x))
	if shown.is_empty():
		v.add_child(Tg.mid(I18n.t("Hələ heç nə yoxdur"), 17.0, u, Tg.MUTED, Tg.BODY))
	if _more and not rows.is_empty():
		var more := Tg.button(I18n.t("Daha çox"), func(): _load(int(rows[rows.size() - 1].id)), false, u, 48.0, not _busy, "", 18.0)
		more.name = "More"
		more.custom_minimum_size.x = 180.0 * u
		more.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(more)


func _row(x: Dictionary) -> Control:
	var u := _u
	var k := kind_of(String(x.kind))
	var delta := int(x.delta)
	var p := Tg.plate(Tg.PANEL, Vector2(12, 6) * u)
	p.name = "Row_%s" % str(x.get("id", ""))
	p.custom_minimum_size.y = 52.0 * u
	var h := Tg.row(u, 12.0)
	p.add_child(h)
	h.add_child(Tg.pic(UiKit.art(k[1]), Vector2(26, 26) * u))
	var when := Time.get_datetime_string_from_unix_time(int(float(x.at) / 1000.0) + 4 * 3600, true).substr(11, 5)
	h.add_child(Tg.para(I18n.t(k[0]) + "  ·  " + when, 17.0, u))
	var d := Tg.words("%s%s Qut" % ["+" if delta > 0 else "−", StoreScreen._num(absi(delta))], 17.0 * u, Tg.ONLINE if delta > 0 else RED, false, Tg.HEAVY)
	d.name = "Delta"
	h.add_child(d)
	return p

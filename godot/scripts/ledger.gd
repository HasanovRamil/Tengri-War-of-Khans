class_name LedgerScreen
extends Control
## The Qut history (mock-up 16): every Qut earned and spent, newest first, by day (Bu gün, Dünən, the date),
## with the balance at the top; all / earned / spent. GET /api/wallet/ledger (the server's ledger, server/economy.ts).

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
	"wallet:daily": ["Gündəlik zəncir", "lp_f_daily"],
	"wallet:restore": ["Zənciri bərpa etdin", "lp_f_daily"],
	"wallet:starter": ["Başlanğıc hədiyyəsi", "lp_chest_standard"],
	"wallet:level": ["Səviyyə mükafatı", "st_badge"],
	"wallet:mission": ["Günlük tapşırıq", "lp_i_swords"],
	"wallet:crate": ["Sandıq açdın", "lp_chest_standard"],
	"wallet:chest": ["Sandıq açdın", "lp_chest_standard"],
	"wallet:weekly": ["Həftəlik sandıq açdın", "lp_weekly"],
	"wallet:ruler": ["Hökmdar aldın", "lp_i_helmet"],
	"wallet:rotation": ["Hökmdar aldın", "lp_i_helmet"],
	"wallet:complete": ["Kolleksiya tamamlandı", "lp_i_collection"],
	"video": ["Video izlədin", "lp_f_video"],
	"online": ["Onlayn oyun", "lp_f_online"],
	"leaderboard": ["Həftəlik liderlik mükafatı", "lp_f_trophy"],
	"itch": ["Qut paketi alındı", "lp_pack1"],
	"play": ["Qut paketi alındı", "lp_pack1"],
	"refund": ["Geri qaytarma", "st_coin"],
	"mail": ["Məktub mükafatı", "yt_i_mail"],
	"admin:gift": ["Hədiyyə", "st_coin"],
	"admin:refund": ["Geri qaytarma", "st_coin"],
	"admin:revoke": ["Geri alındı", "st_coin"],
	"game": ["Oyun", "lp_i_swords"],
	"invite": ["Dəvət hədiyyəsi", "lp_f_online"],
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
	return [kind, "st_coin"]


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
	var parts := Yurt.frame(self, I18n.t("Qut tarixçəsi"), _back, {"no_panel": true, "qut_pill": true})
	_u = parts.u
	_wide = parts.wide
	var u := _u
	var body: VBoxContainer = parts.body
	body.add_theme_constant_override("separation", int(12 * u))
	var t := Lp.tabs([["all", I18n.t("Hamısı")], ["in", I18n.t("Qazanılan")], ["out", I18n.t("Xərclənən")]], filter, func(id: String): filter = id; _build(), u, 50.0)
	t.name = "Filter"
	body.add_child(t)
	if not loaded or error != "":
		body.add_child(Lp.tc(error if error != "" else "⟳  " + I18n.t("Yüklənir…"), 17.0, Lp.RED if error != "" else Lp.SOFT, u, true))
		return
	var shown := rows.filter(func(x): return int(x.delta) != 0 and (filter == "all" or (filter == "in" and int(x.delta) > 0) or (filter == "out" and int(x.delta) < 0)))
	var box := Lp.panel(u, Color.WHITE, 18.0)
	box.name = "List"
	if _wide:
		box.custom_minimum_size.x = 860.0 * u
		box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var v := Lp.v(u, 8)
	box.add_child(v)
	var last := ""
	for x in shown:
		var head := day_head(float(x.at))
		if head != last:
			last = head
			v.add_child(Lp.t(I18n.upper(head), 17.0, Lp.CREAM, u))
		v.add_child(_row(x))
	if shown.is_empty():
		v.add_child(Lp.tc(I18n.t("Hələ heç nə yoxdur"), 17.0, Lp.SOFT, u))
	if _more and not rows.is_empty():
		var more := Lp.wood(I18n.t("Daha çox"), func(): _load(int(rows[rows.size() - 1].id)), u, 46.0, not _busy)
		more.name = "More"
		more.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(more)
	body.add_child(box)


func _row(x: Dictionary) -> Control:
	var u := _u
	var k := kind_of(String(x.kind))
	var delta := int(x.delta)
	var p := Lp.plate(u, Color.WHITE, 14.0)
	p.name = "Row_%s" % str(x.get("id", ""))
	var h := Lp.h(u, 12)
	h.add_child(Lp.img(k[1], Vector2(40, 36), u))
	var when := Time.get_datetime_string_from_unix_time(int(float(x.at) / 1000.0) + 4 * 3600, true).substr(11, 5)
	var l := Lp.t(I18n.t(k[0]) + "  ·  " + when, 17.0, Lp.CREAM, u)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	h.add_child(l)
	var d := Lp.t("%s%s QUT" % ["+" if delta > 0 else "−", Lp.num(absi(delta))], 18.0, Lp.GREEN if delta > 0 else Lp.RED, u)
	d.name = "Delta"
	h.add_child(d)
	h.add_child(Lp.img("st_coin", Vector2(28, 28), u))
	p.add_child(h)
	return p

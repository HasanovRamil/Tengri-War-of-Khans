class_name ArmyView
extends RefCounted
## A ruler's army (Ordu 10 / 11 / 12): "N fərqli əsgər", the 9 common soldiers under the state's own names
## and the ruler's own soldiers (gold), each with its numbers and trait. Used by the store and by "Oyunu qur".

const COMMON := ["warrior", "spearman", "archer", "rider", "horseArcher", "catapult", "boat", "ship", "bigShip"]
## The one order soldiers are listed in, everywhere: on foot, mounted, the catapult, then the ships
const ORDER := ["militia", "warrior", "spearman", "archer", "rider", "horseArcher", "catapult", "boat", "ship", "bigShip"]
const TRAITS := {
	"openField": "Açıq çöldəki düşmənə +1 hücum",
	"forest": "Meşədəki düşmənə +1 hücum",
	"vsCity": "Şəhərdəki düşmənə +1 hücum",
	"vsCav": "Atlılara qarşı +1 hücum",
	"vsFoot": "Piyadaya qarşı +1 hücum",
	"enemyLand": "Düşmən torpağında +1 hücum",
	"pierce": "Vurduğu düşmənin müdafiəsi -1",
	"vsElephant": "Fillərə qarşı 2 qat zərər",
	"cityDef": "Öz şəhərində +1 müdafiə",
	"mountainDef": "Dağda +1 müdafiə",
}


## The soldiers a ruler (level 0…2) leads: the 9 common ones and army[0…level]
static func units_of(civ: String, level: int, royal := "") -> Array:
	var out := COMMON.duplicate()
	# the 10+1 army: ten common soldiers (the nine and the city guard) and the ruler's own 11th
	if royal != "":
		out.append("militia")
		out.append(royal)
		return out
	var army: Array = Rules.army_of(civ)
	for i in mini(level + 1, army.size()):
		out.append(army[i])
	return out


## Soldier types in the fixed ORDER; a state's or ruler's own soldiers stand after the land ones, before the ships.
## The rules list them in the order the techs were learnt, so the buttons changed places from game to game.
static func in_order(types: Array) -> Array:
	var out := []
	for ut in ORDER:
		if types.has(ut) and not Rules.is_naval(ut):
			out.append(ut)
	for ut in types:
		if not ORDER.has(String(ut)):
			out.append(ut)
	for ut in ORDER:
		if types.has(ut) and Rules.is_naval(ut):
			out.append(ut)
	return out


## "10 fərqli əsgər" for ruler level 0
static func count_text(civ: String, level: int, royal := "") -> String:
	return I18n.t("{n} fərqli əsgər", {"n": units_of(civ, level, royal).size()})


## The trait sentence of a soldier ("" = none)
static func trait_text(type: String) -> String:
	var tr := Rules.unit_trait(type)
	return I18n.t(TRAITS[tr]) if TRAITS.has(tr) else ""


## A soldier history does not know in this state, added so that everyone leads the same army (shared/civs.json "added",
## written by scripts/equal-units.py). "" = nothing to say
static func side_note(civ: String, ut: String, rid := "") -> String:
	var c: Dictionary = Data.civ(civ)
	if not c.get("added", []).has(ut):
		return ""
	if ut == "catapult":
		if c.get("addedNot", []).has(rid):
			return ""
		return I18n.t("Tarixi mənbələrdə bu dövlətin mancanağı yoxdur. Tərəflər bərabər olsun deyə əlavə edilib.")
	return I18n.t("Tarixi mənbələrdə bu dövlətin belə gəmisi yoxdur. Tərəflər bərabər olsun deyə əlavə edilib.")


## The army as a block of cards. `columns`: 1 on a phone, 2–3 in a wide window; `compact` = the short form
## `real_s` / `pid`: in a game, the cards show that player's real numbers and each soldier's price
static func build(civ: String, level: int, columns := 2, compact := false, real_s := {}, pid := "", royal := "") -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	var army: Array = [royal] if royal != "" else Rules.army_of(civ)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	v.add_child(head)
	var t := UiKit.title("⚔  " + count_text(civ, level, royal), 22, UiKit.GOLD)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	# the three rulers side by side: 10 · 11 · 12, the chosen one lit (a roster ruler: one army, 10+1)
	for i in (0 if royal != "" else 3):
		var pill := PanelContainer.new()
		var ps := UiKit.box(UiKit.GOLD if i == level else UiKit.PANEL2, 12)
		ps.content_margin_left = 10
		ps.content_margin_right = 10
		ps.content_margin_top = 2
		ps.content_margin_bottom = 2
		pill.add_theme_stylebox_override("panel", ps)
		var pl := UiKit.label(str(10 + i), 15, UiKit.ON_GOLD if i == level else UiKit.DIM, true)
		pl.autowrap_mode = TextServer.AUTOWRAP_OFF
		pill.add_child(pl)
		pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(pill)
	# the techs the state starts with: the cards show the numbers of the first turn. Every own
	# research counted as learnt made each land unit +1 defence here (Ghulam guard and the like) while
	# the game's own army list showed the real, lower value
	var own_ids: Array = Data.starting_techs(civ, "", level)
	var card_s := {"players": [{"id": "_card", "civId": civ, "techs": own_ids, "ruler": level}]}
	var grid := GridContainer.new()
	grid.columns = maxi(1, columns)
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	v.add_child(grid)
	var list := units_of(civ, level, royal)
	if royal != "":
		level = 0
	# the ruler's own soldiers first
	var ordered := []
	for i in range(army.size() - 1, -1, -1):
		if list.has(army[i]):
			ordered.append(army[i])
	if not compact:
		ordered.append_array(in_order(COMMON + (["militia"] if royal != "" else [])))
	for ut in ordered:
		var own := army.has(ut)
		var newest := own and army.find(ut) == level
		grid.add_child(_card(civ, ut, real_s if pid != "" else card_s, own, newest, 1 if royal != "" and own else army.find(ut), pid, SoldierArt.ruler_of_royal(royal)))
	if compact:
		var rest := UiKit.label(I18n.t("+ 9 adi əsgər: piyada, nizəçi, oxçu, atlı, atlı oxçu, mancanaq və 3 gəmi"), 14, UiKit.DIM)
		v.add_child(rest)
	return v


static func _card(civ: String, ut: String, card_s: Dictionary, own: bool, newest: bool, slot: int, pid := "", rid := "") -> Control:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := UiKit.box(Color("3f342b") if own else UiKit.PANEL, 12, UiKit.GOLD if own else UiKit.LINE)
	if newest:
		sb.set_border_width_all(2)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	card.add_theme_stylebox_override("panel", sb)
	# the soldier's picture on the left, its name and numbers beside it
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)
	var ruler := int(Rules.ruler_level(Rules.player(card_s, pid if pid != "" else "_card")))
	var col_hex = Rules.player(card_s, pid).get("color") if pid != "" else null
	var team := Color(String(col_hex)) if col_hex != null else Color(String(Data.civ(civ).get("color", "#e9b949")))
	row.add_child(unit_picture(civ, ut, ruler, team, 64.0, rid))
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 4)
	cv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(cv)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	cv.add_child(top)
	if own:
		var badge := UiKit.label(str(10 + slot), 13, UiKit.ON_GOLD, true)
		badge.autowrap_mode = TextServer.AUTOWRAP_OFF
		var bs := UiKit.box(UiKit.GOLD, 8)
		bs.content_margin_left = 6
		bs.content_margin_right = 6
		bs.content_margin_top = 0
		bs.content_margin_bottom = 0
		badge.add_theme_stylebox_override("normal", bs)
		badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top.add_child(badge)
	var nm := UiKit.label(I18n.unit_name(ut, civ, rid), 16, UiKit.GOLD if own else UiKit.TEXT, true)
	nm.autowrap_mode = TextServer.AUTOWRAP_OFF
	nm.clip_text = true
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(nm)
	var st: Dictionary = Rules.unit_stats(card_s, {"type": ut, "owner": pid if pid != "" else "_card"})
	var line := "❤ %d   ⚔ %d   🛡 %d   ➜ %d   🏹 %d" % [int(st.hp), int(st.attack), int(st.defense), int(st.move), int(st.range)]
	var sl := UiKit.label(line, 14, UiKit.TEXT)
	sl.autowrap_mode = TextServer.AUTOWRAP_OFF
	cv.add_child(sl)
	# the price on every card, with why it differs from the usual one (outside a game: before any research)
	var buyer: Dictionary = Rules.player(card_s, pid) if pid != "" else {"id": "_card", "civId": civ, "techs": []}
	if Data.units.cost.has(ut):
		add_price(cv, buyer, ut, 13)
	var tt := trait_text(ut)
	if tt != "":
		cv.add_child(UiKit.label("✦ " + tt, 13, UiKit.TURQ))
	var note := side_note(civ, ut, SoldierArt.ruler_of(buyer) if pid != "" else rid)
	if note != "":
		var nl := UiKit.label(note, 13, UiKit.DIM)
		nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cv.add_child(nl)
	return card


## "Qiymət: 🍖3", then one line for each reason it differs from the usual price of this soldier
## (Rules.unit_cost_parts): a stronger soldier of this state, the state's weak side, a research
static func add_price(box: Control, buyer: Dictionary, ut: String, size := 13) -> void:
	var info: Dictionary = Rules.unit_cost_parts(buyer, ut)
	box.add_child(UiKit.label(I18n.t("Qiymət") + ": " + UiKit.cost_text(info.cost), size, UiKit.TEXT))
	if info.parts.is_empty():
		return
	box.add_child(UiKit.label(I18n.t("Adi qiymət") + ": " + UiKit.cost_text(info.base), size - 1, UiKit.DIM))
	for line in price_reasons(buyer, ut, info.parts):
		var l := UiKit.label(line[0], size - 1, line[1])
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(l)


## [text, colour] for each price step: "+🍖1 · Döyüş üslubu: Piyada +1 yemək"
static func price_reasons(buyer: Dictionary, ut: String, parts: Array) -> Array:
	var out := []
	var civ := String(buyer.civId)
	for part in parts:
		var delta := delta_text(part.delta)
		var up := false
		for k in part.delta:
			if int(part.delta[k]) > 0:
				up = true
		var why := ""
		match String(part.kind):
			"strong":
				why = I18n.t("Bu dövlətin {u} adi əsgərdən güclüdür: qiyməti gücünə görədir", {"u": I18n.unit_name(ut, civ, SoldierArt.ruler_of(buyer))}) if up else I18n.t("Bu dövlətin {u} adi əsgərdən zəifdir: ucuzdur", {"u": I18n.unit_name(ut, civ, SoldierArt.ruler_of(buyer))})
			"doctrine":
				var doc := I18n.civ_doctrine(civ)
				why = I18n.t("Döyüş üslubu") + ": " + (String(doc[1]) if doc.size() >= 2 else "")
			"armor":
				why = I18n.t("{tech} araşdırması: piyada və atlı 1 daş baha", {"tech": I18n.tech_name(String(part.get("tech", "armor")))})
			"armada":
				why = I18n.t("Armada: böyük gəmi 2 taxta ucuz")
			"camp":
				why = I18n.t("{tech} araşdırması: 1 ət ucuz", {"tech": I18n.tech_name("camp")})
		out.append(["%s · %s" % [delta, why], Color("ff8a80") if up else Color("7ddc7d")])
	return out


## "+🍖1 −🪵2"
static func delta_text(delta: Dictionary) -> String:
	var bits := PackedStringArray()
	for k in ["food", "wood", "stone", "gold"]:
		var n := int(delta.get(k, 0))
		if n != 0:
			bits.append(("+" if n > 0 else "−") + Diplomacy.RES_ICON[k] + str(absi(n)))
	return " ".join(bits)


## A soldier's picture in a square of `sz`: the painted one of this state and ruler (art/units), or,
## for a state without painted soldiers, the map's own little figure in the player's colour
static func unit_picture(civ: String, ut: String, ruler: int, team: Color, sz := 64.0, rid := "") -> Control:
	var pic := Control.new()
	pic.custom_minimum_size = Vector2(sz, sz)
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var art: Texture2D = UnitView2D.soldier_art(civ, ut, ruler + 1, rid)
	if art == null:
		pic.material = MapArt.material()
	pic.draw.connect(func():
		pic.draw_circle(Vector2(sz, sz) / 2, sz / 2, Color(UiKit.PANEL2, 0.9))
		if art != null:
			pic.draw_texture_rect(art, Rect2(Vector2(sz * 0.04, sz * 0.02), Vector2(sz * 0.92, sz * 0.92)), false)
		else:
			# the little figures stand with their feet at the anchor and are about 40 px tall
			var k := sz / 52.0
			pic.draw_set_transform(Vector2(sz / 2, sz * 0.86), 0.0, Vector2(k, k))
			MapArt.unit(pic, ut, civ, Vector2.ZERO, team)
			pic.draw_set_transform(Vector2.ZERO))
	return pic

class_name Diplomacy
extends RefCounted
## Port of src/game/diplomacy.ts: war / peace / alliance, offers and the computer's judgement.

const RES := ["food", "wood", "stone", "gold"]
const RES_ICON := {"food": "🍖", "wood": "🪵", "stone": "🪨", "gold": "🪙"}
const WAR_GRACE_ROUNDS := 3


static func dip(s: Dictionary) -> Dictionary:
	if s.get("diplomacy") == null:
		s.diplomacy = {"relations": {}, "since": {}, "offers": []}
	return s.diplomacy


static func key(a: String, b: String) -> String:
	return a + "|" + b if a < b else b + "|" + a


static func relation(s: Dictionary, a: String, b: String) -> String:
	if a == b:
		return "alliance"
	var d = s.get("diplomacy")
	if d == null:
		return "war"
	return d.relations.get(key(a, b), "war")


static func set_relation(s: Dictionary, a: String, b: String, t: String) -> void:
	var d := dip(s)
	d.relations[key(a, b)] = t
	d.since[key(a, b)] = s.round


static func treaty_age(s: Dictionary, a: String, b: String) -> int:
	var d = s.get("diplomacy")
	var at = d.since.get(key(a, b)) if d != null else null
	return s.round if at == null else s.round - at


static func war_grace_remaining(s: Dictionary, a: String, b: String) -> int:
	if relation(s, a, b) != "war":
		return 0
	var d = s.get("diplomacy")
	var until = d.get("warGrace", {}).get(key(a, b)) if d != null else null
	return maxi(0, int(until) - int(s.round)) if until != null else 0


static func in_war_grace(s: Dictionary, a: String, b: String) -> bool:
	return b != null and b != "" and b != a and war_grace_remaining(s, a, b) > 0


static func hostile(s: Dictionary, a: String, b) -> bool:
	if not b:
		return true
	var _d = s.get("diplomacy")
	var _wg = _d.get("warGrace", {}).get(key(a, b)) if _d != null else null
	if _wg != null and int(s.round) < int(_wg):
		return false
	return a != b and relation(s, a, b) == "war"


static func allies(s: Dictionary, pid: String) -> Array:
	var out := []
	for p in s.players:
		if p.alive and p.id != pid and relation(s, pid, p.id) == "alliance":
			out.append(p.id)
	return out


static func deal_empty(d: Dictionary) -> bool:
	for k in RES:
		if d.get(k, 0) > 0:
			return false
	return d.get("cities", []).size() == 0


static func deal_text(s: Dictionary, d: Dictionary) -> String:
	var parts := PackedStringArray()
	for k in RES:
		if d.get(k, 0) > 0:
			parts.append(RES_ICON[k] + str(d[k]))
	for id in d.get("cities", []):
		var c = s.cities.get(id)
		parts.append("🏠" + (c.name if c != null else "?"))
	return " ".join(parts) if parts.size() else "—"


## Why this player can't hand over this deal right now: {text, params} or null
static func deal_blocker(s: Dictionary, pid: String, d: Dictionary, resources_paid := false):
	var p = Rules.find_player(s, pid)
	if p == null or not p.alive:
		return {"text": "Oyunçu artıq yoxdur"}
	if not resources_paid:
		for k in RES:
			var n: int = d.get(k, 0)
			if n < 0 or n > p.resources[k]:
				return {"text": "{player}: {res} çatmır", "params": {"player": "@player:" + pid, "res": RES_ICON[k]}}
	for id in d.get("cities", []):
		var c = s.cities.get(id)
		if c == null or c.get("owner") != pid:
			return {"text": "{city} artıq bu oyunçunun deyil", "params": {"city": c.name if c != null else "?"}}
		if c.isCapital:
			return {"text": "Paytaxtı vermək olmaz"}
	return null


static func _hand(s: Dictionary, from: Dictionary, to: Dictionary, d: Dictionary, resources_paid := false) -> void:
	for k in RES:
		var n: int = d.get(k, 0)
		if not resources_paid:
			from.resources[k] -= n
			if not from.has("stats"):
				from.stats = {"earned": {"food": 0, "wood": 0, "stone": 0, "gold": 0}, "spent": {"food": 0, "wood": 0, "stone": 0, "gold": 0}, "trainedByType": {}, "unitsTrained": 0, "unitsKilled": 0, "unitsLost": 0, "buildingsBuilt": 0, "citiesCaptured": 0, "peakCities": 0, "techsCount": 0}
			from.stats.spent[k] = int(from.stats.spent.get(k, 0)) + n
		to.resources[k] += n
	for id in d.get("cities", []):
		Rules.set_city_owner(s, s.cities[id], to.id)


static func execute_offer(s: Dictionary, o: Dictionary):
	var from = Rules.find_player(s, o.from)
	var to = Rules.find_player(s, o.to)
	if from == null or not from.alive or to == null or not to.alive:
		return {"text": "Oyunçu artıq yoxdur"}
	var paid: bool = o.get("paid", false)
	var why = deal_blocker(s, o.from, o.give, paid)
	if why == null:
		why = deal_blocker(s, o.to, o.want)
	if why != null:
		return why
	_hand(s, from, to, o.give, paid)
	_hand(s, to, from, o.want)
	var treaty = o.get("treaty")
	if treaty == "peace":
		if to.civId == "goldenHorde" and o.give.get("gold", 0):
			to.resources.gold += floori(o.give.gold / 2.0)
		if from.civId == "goldenHorde" and o.want.get("gold", 0):
			from.resources.gold += floori(o.want.gold / 2.0)
	if treaty == "peace" and relation(s, o.from, o.to) == "war":
		set_relation(s, o.from, o.to, "peace")
	if treaty == "alliance":
		set_relation(s, o.from, o.to, "alliance")
	return null


static func has_offer_room(s: Dictionary, from: String, to: String) -> bool:
	var d = s.get("diplomacy")
	if d == null:
		return true
	for o in d.offers:
		if o.from == from and o.to == to:
			return false
	return true


## Give the sender back what was set aside for an offer that will not happen
static func refund_offer(s: Dictionary, o: Dictionary) -> void:
	if not o.get("paid", false):
		return
	var from = Rules.find_player(s, o.from)
	if from == null or not from.alive:
		return
	for k in RES:
		var amount: int = int(o.give.get(k, 0))
		from.resources[k] += amount
		if from.has("stats"):
			from.stats.spent[k] = maxi(0, int(from.stats.spent.get(k, 0)) - amount)
	o.paid = false


## Tələb: the sender's army must be at least this many times stronger
const DEMAND_RATIO := 1.5


static func remove_offer(s: Dictionary, id: String) -> void:
	var d := dip(s)
	d.offers = d.offers.filter(func(o): return o.id != id)


static func expire_offers(s: Dictionary) -> void:
	var d = s.get("diplomacy")
	if d == null:
		return
	var alive := {}
	for p in s.players:
		if p.alive:
			alive[p.id] = true
	var limit := Data.num("offerRounds")
	var keep := func(o): return alive.has(o.from) and alive.has(o.to) and s.round - o.round < limit
	for o in d.offers:
		if not keep.call(o):
			refund_offer(s, o)
	d.offers = d.offers.filter(keep)


static func power(s: Dictionary, pid: String) -> int:
	var sum := 0
	for id in s.units:
		var u: Dictionary = s.units[id]
		if u.owner != pid:
			continue
		var all := [u]
		all.append_array(u.get("cargo", []))
		for x in all:
			sum += 2 if x.type == "king" else (6 if x.type == "commander" else 3 + (1 if x.hp >= 10 else 0))
	for id in s.cities:
		var c: Dictionary = s.cities[id]
		if c.get("owner") == pid:
			sum += 2 + c.level + (3 if c.walls else 0)
	return sum


static func res_value(p: Dictionary, k: String) -> float:
	var have: int = p.resources[k]
	var base := 1.2 if k == "gold" else (1.0 if k == "stone" else 0.8)
	return base * 1.5 if have < 4 else (base * 0.6 if have > 20 else base)


static func deal_value(s: Dictionary, p: Dictionary, d: Dictionary, giving: bool) -> float:
	var v := 0.0
	for k in RES:
		v += d.get(k, 0) * res_value(p, k)
	for id in d.get("cities", []):
		var c = s.cities.get(id)
		if c != null:
			v += (45 + c.level * 20) if giving else (30 + c.level * 15)
	return v


static func ai_accepts(s: Dictionary, o: Dictionary) -> bool:
	var me = Rules.find_player(s, o.to)
	if me == null:
		return false
	var get_v := deal_value(s, me, o.give, false)
	var give_v := deal_value(s, me, o.want, true)
	var mine := power(s, me.id)
	var theirs := power(s, o.from)
	var rel := relation(s, me.id, o.from)
	var diff: String = s.get("difficulty", "normal")
	var treaty = o.get("treaty")
	if o.get("demand", false):
		# yield to a much stronger army, but towns only to an overwhelming one
		var ratio: float = float(theirs) / float(maxi(1, mine))
		if ratio < DEMAND_RATIO:
			return false
		if o.want.get("cities", []).size() > 0 and ratio < 2.5:
			return false
		return give_v <= (60 if ratio >= 2.5 else 30)
	if treaty == "peace" and rel == "war":
		var strong := 2.0 if diff == "easy" else (1.1 if diff == "khagan" else (1.25 if diff == "hard" else 1.4))
		var extra := 6 if diff == "khagan" else (3 if diff == "hard" else 0)
		var need: float = (6 + extra + (mine - theirs)) if mine > theirs * strong else extra
		return get_v - give_v >= need
	if treaty == "alliance":
		if rel == "war":
			return false
		if treaty_age(s, me.id, o.from) < 3 and get_v - give_v < 10:
			return false
		var common := false
		for x in s.players:
			if x.alive and x.id != me.id and x.id != o.from and relation(s, me.id, x.id) == "war" and relation(s, o.from, x.id) == "war" and me.get("met", []).has(x.id):
				common = true
				break
		return (common or get_v - give_v >= 10) and get_v >= give_v
	if give_v == 0:
		return true
	return get_v >= give_v * 1.15


static func ai_diplomacy(s: Dictionary, pid: String, rnd: Callable) -> Array:
	var me = Rules.find_player(s, pid)
	if me == null or not me.alive:
		return []
	var out := []
	var d := dip(s)
	var last: Dictionary = d.get("lastOffer", {}) if d.get("lastOffer") != null else {}
	var can_offer := func(to: String, gap: int) -> bool:
		if s.round - int(last.get(pid + ">" + to, -99)) < gap:
			return false
		for o in d.offers:
			if o.from == pid and o.to == to:
				return false
		return true
	var mine := power(s, pid)
	# İttifaqsız mode: war only, no offers of any kind
	var can_talk: bool = Data.has_tech(me.techs, me.civId, "embassy") and s.get("diplomacyMode") != "noAlliance"
	var can_ally: bool = can_talk and Data.has_tech(me.techs, me.civId, "covenant") and not s.get("teamMode", false)
	var losses := {}
	for e in s.lastEvents:
		if e.kind == "capture" and e.get("from") == pid:
			losses[e.playerId] = losses.get(e.playerId, 0) + 3
		if e.kind == "attack" and e.killed and e.targetOwner == pid:
			losses[e.playerId] = losses.get(e.playerId, 0) + 1
	var met: Array = me.get("met", [])
	for other in s.players:
		if not other.alive or other.id == pid or not met.has(other.id):
			continue
		var rel := relation(s, pid, other.id)
		var theirs := power(s, other.id)
		var lost: int = losses.get(other.id, 0)
		if rel == "war":
			var beaten: bool = lost > 0 and mine <= theirs * 1.1
			var outmatched: bool = mine < theirs * 0.6 and lost > 0
			if can_talk and (beaten or outmatched) and can_offer.call(other.id, 4):
				var tribute := mini(me.resources.gold, 2 + 2 * lost)
				out.append({"kind": "offer", "to": other.id, "give": {"gold": tribute} if tribute > 0 else {}, "want": {}, "treaty": "peace"})
		elif rel == "peace":
			var age := treaty_age(s, pid, other.id)
			var bored: bool = me.techs.size() >= 40
			var diff: String = s.get("difficulty", "normal")
			var ratio := 1.3 if diff == "khagan" else (1.7 if diff == "hard" else (1.3 if bored else 2.2))
			var min_age := 5 if diff == "khagan" else (7 if diff == "hard" else 10)
			var chance := 0.35 if diff == "khagan" else (0.2 if diff == "hard" else (0.3 if bored else 0.12))
			var war := false
			if diff != "easy" and age >= min_age and mine > theirs * ratio:
				if rnd.call() < chance and (me.get("team") == null or me.get("team") != other.get("team")):
					war = true
			if war:
				out.append({"kind": "declareWar", "target": other.id})
			elif can_ally and age >= 4 and can_offer.call(other.id, 8) and rnd.call() < 0.15:
				out.append({"kind": "offer", "to": other.id, "give": {}, "want": {}, "treaty": "alliance"})
		if can_talk and rel != "war" and can_offer.call(other.id, 5):
			var rich = null
			for k in RES:
				if me.resources[k] >= 16:
					rich = k
					break
			var poor = null
			for k in RES:
				if me.resources[k] <= 2 and k != rich:
					poor = k
					break
			if rich != null and poor != null and rnd.call() < 0.3:
				out.append({"kind": "offer", "to": other.id, "give": {rich: 6}, "want": {poor: 4}})
			elif rel == "peace" and mine >= theirs * 2.5 and other.resources.gold >= 8 and rnd.call() < 0.08:
				# a far stronger ruler asks a weak neighbour for tribute
				out.append({"kind": "offer", "to": other.id, "give": {}, "want": {"gold": mini(10, other.resources.gold)}, "demand": true})
	return out

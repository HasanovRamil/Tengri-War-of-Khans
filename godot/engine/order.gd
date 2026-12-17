class_name TurnOrder
extends RefCounted
## Port of src/game/order.ts: drawn once, then played as a fair saved schedule (see build_schedule).


static func is_bot(p: Dictionary) -> bool:
	return p.isAI or p.get("controlledBy") == "bot"


## A whole number 0…n-1 from a seed (the game's own rng is not touched)
class SeededPick:
	var a: int

	func _init(seed: int) -> void:
		a = JS.u32(seed ^ 0x9e3779b9)

	func pick(n: int) -> int:
		a = JS.u32(a + 0x6d2b79f5)
		var t := JS.i32(a)
		t = JS.imul(t ^ JS.ushr(t, 15), t | 1)
		t = JS.i32(t ^ JS.i32(t + JS.imul(t ^ JS.ushr(t, 7), t | 61)))
		return floori(float(JS.u32(t ^ JS.ushr(t, 14))) / 4294967296.0 * n)


## Shuffles 1…N and hands one number to each ruler in list order: {order, draw}
static func draw_turn_order(ids: Array, pick: Callable) -> Dictionary:
	var nums := []
	for i in ids.size():
		nums.append(i + 1)
	var i := nums.size() - 1
	while i > 0:
		var j := maxi(0, mini(i, floori(pick.call(i + 1))))
		var t = nums[i]
		nums[i] = nums[j]
		nums[j] = t
		i -= 1
	var draw := {}
	for k in ids.size():
		draw[ids[k]] = nums[k]
	var order := ids.duplicate()
	JS.stable_sort(order, func(x, y): return draw[x] - draw[y])
	return {"order": order, "draw": draw}


## Fair turn order (src/game/order.ts, docs/fair-turn-order.md): each epoch plays a saved 2N-round schedule,
## base order rotated by r then reversed; round r plays rows[(r - start) mod 2N]. Nothing is random.
static func build_schedule(base: Array) -> Array:
	var n := base.size()
	if n < 2:
		return [base.duplicate()]
	var rows := []
	for r in n:
		var f := []
		for i in n:
			f.append(base[(i + r) % n])
		rows.append(f)
		var b := f.duplicate()
		b.reverse()
		rows.append(b)
	return rows


static func _same_list(a: Variant, b: Array) -> bool:
	if not (a is Array) or a.size() != b.size():
		return false
	for i in b.size():
		if a[i] != b[i]:
			return false
	return true


## Survivors as listed in the lot order, then anyone alive the list misses (never skipped)
static func _listed(s: Dictionary) -> Array:
	var ids: Array
	if s.get("turnOrder") != null:
		ids = s.turnOrder
	else:
		ids = s.players.map(func(p): return p.id)
	var out := []
	for id in ids:
		var p = Rules.find_player(s, id)
		if p != null and p.alive:
			out.append(p)
	for p in s.players:
		if p.alive and not ids.has(p.id):
			out.append(p)
	return out


## The saved plan if it still belongs to the lot order, else the one an older save gets (from this round's old rotation)
static func _plan_of(s: Dictionary) -> Dictionary:
	var lot: Array
	if s.get("turnOrder") != null:
		lot = s.turnOrder
	else:
		lot = s.players.map(func(p): return p.id)
	var saved = s.get("turnPlan")
	if saved != null and _same_list(saved.get("lot"), lot) and saved.rows.size() > 0:
		return saved
	var rnd := maxi(1, int(s.get("round", 1)))
	var alive: Array = _listed(s).map(func(p): return p.id)
	var offset := (rnd - 1) % alive.size() if alive.size() > 0 else 0
	var base := []
	for i in alive.size():
		base.append(alive[(i + offset) % alive.size()])
	return {"lot": lot.duplicate(), "start": rnd, "epoch": 0, "rows": build_schedule(base)}


static func _order_ids(s: Dictionary, plan: Dictionary, rnd: int) -> Array:
	var rows: Array = plan.rows
	var row: Array = rows[posmod(rnd - int(plan.start), rows.size())]
	var alive_ids: Array = _listed(s).map(func(p): return p.id)
	var out := []
	for id in row:
		if alive_ids.has(id):
			out.append(id)
	for id in alive_ids:
		if not out.has(id):
			out.append(id)
	return out


## Older saves: the lot order once (from the player list) and the schedule once (from this round on)
static func ensure(s: Dictionary) -> void:
	if s.get("turnOrder") == null:
		var ids := []
		for p in s.players:
			if p.alive:
				ids.append(p.id)
		s.turnOrder = ids
	var plan := _plan_of(s)
	if not is_same(plan, s.get("turnPlan")):
		s.turnPlan = plan


## Players who act this round, read from the saved schedule
static func turn_order(s: Dictionary) -> Array:
	var ids := _order_ids(s, _plan_of(s), int(s.get("round", 1)))
	return ids.map(func(id): return Rules.find_player(s, id))


## A knocked-out ruler leaves the order (end of a round, before the round number grows). The others start a
## new schedule next round from the order they would have had, so the next starter does not change.
static func drop(s: Dictionary, id: String) -> void:
	var ids = s.get("turnOrder")
	if ids == null or not ids.has(id):
		return
	var rnd := int(s.get("round", 1))
	var plan := _plan_of(s)
	var next := _order_ids(s, plan, rnd + 1).filter(func(x): return x != id)
	s.turnOrder = ids.filter(func(x): return x != id)
	s.turnPlan = {"lot": s.turnOrder.duplicate(), "start": rnd + 1, "epoch": int(plan.epoch) + 1, "rows": build_schedule(next)}

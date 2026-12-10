class_name TurnOrder
extends RefCounted
## Port of src/game/order.ts: drawn once, then rotated among surviving players each round.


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


static func ensure(s: Dictionary) -> void:
	if s.get("turnOrder") == null:
		var ids := []
		for p in s.players:
			if p.alive:
				ids.append(p.id)
		s.turnOrder = ids


static func turn_order(s: Dictionary) -> Array:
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
	if out.size() < 2:
		return out
	var offset := maxi(0, int(s.get("round", 1)) - 1) % out.size()
	var rotated: Array = []
	for i in out.size():
		rotated.append(out[(i + offset) % out.size()])
	return rotated


## A knocked-out ruler leaves the order (end of a round, before the round number grows). The list is
## re-anchored so the rotation goes on from where it was (src/game/order.ts → dropFromOrder).
static func drop(s: Dictionary, id: String) -> void:
	var ids = s.get("turnOrder")
	if ids == null or not ids.has(id):
		return
	var n: int = ids.size()
	var next: Array = []
	for i in n:
		var x = ids[(i + int(s.round)) % n]
		if x != id:
			next.append(x)
	var m: int = next.size()
	var out: Array = []
	for i in m:
		out.append(next[posmod(i - int(s.round), m)])
	s.turnOrder = out

class_name Turn
extends RefCounted
## Port of src/game/turn.ts: movement, combat and capture resolve per ruler in rotating order.
## Other phases retain their shared rules and replay events (lastEvents).

const TILE_EVENTS := ["build", "upgrade", "capture", "levelUp", "assign", "deal", "eliminated", "demolish", "clearForest"]


static func clone(s: Dictionary) -> Dictionary:
	return s.duplicate(true)


## frames: optional Array that receives {state, events} replay steps
static func resolve_round(prev: Dictionary, orders: Dictionary, frames = null) -> Dictionary:
	var s := clone(prev)
	for p in s.players:
		_ensure_stats(s, p.id)
	var ev := []
	# Replay is opt-in: AI planning and tests that pass no pre-seeded frame array
	# avoid all snapshot work. Keep a stable tile snapshot and refresh it only
	# after events known to alter map visuals.
	var replay_enabled: bool = frames is Array and not frames.is_empty()
	var tile_snapshot: Array = s.tiles.duplicate(true) if replay_enabled else []
	var snap_event_cursor := 0
	var snap := func() -> void:
		if not replay_enabled:
			return
		var tile_changed := false
		for event_index in range(snap_event_cursor, ev.size()):
			if TILE_EVENTS.has(str(ev[event_index].get("kind", ""))):
				tile_changed = true
				break
		snap_event_cursor = ev.size()
		if tile_changed:
			# only the changed tiles are new copies (a building changes one tile, not the 1024 of a 32×32 map)
			var tiles := []
			tiles.resize(s.tiles.size())
			for i in s.tiles.size():
				var t = s.tiles[i]
				tiles[i] = tile_snapshot[i] if i < tile_snapshot.size() and tile_snapshot[i] == t else t.duplicate(true)
			tile_snapshot = tiles
		# Structural sharing: a unit, city or player that did not change since the previous frame is the
		# previous frame's own copy. A full copy per event grew with the army: on a 32×32 map with 9 states
		# one round's frames took several hundred MB (frames are read only, nothing writes into them).
		var prev_snap: Dictionary = frames[frames.size() - 1].state
		var snapshot := s.duplicate(false)
		for key in s:
			if key == "tiles":
				snapshot[key] = tile_snapshot
			elif key == "lastEvents":
				snapshot[key] = []  # the replay reads the events from the final state
			elif (key == "units" or key == "cities") and s[key] is Dictionary and prev_snap.get(key) is Dictionary:
				var old: Dictionary = prev_snap[key]
				var now := {}
				for id in s[key]:
					var v = s[key][id]
					now[id] = old[id] if old.has(id) and old[id] == v else v.duplicate(true)
				snapshot[key] = now
			elif key == "players" and s[key] is Array and prev_snap.get(key) is Array:
				var old_ps: Array = prev_snap[key]
				var ps := []
				for i in s[key].size():
					var pl = s[key][i]
					ps.append(old_ps[i] if i < old_ps.size() and old_ps[i] == pl else pl.duplicate(true))
				snapshot[key] = ps
			elif s[key] is Dictionary or s[key] is Array:
				snapshot[key] = s[key].duplicate(true)
		frames.append({"state": snapshot, "events": ev.size()})
	TurnOrder.ensure(s)
	refloat_ships(s)
	for id in s.units:
		var u: Dictionary = s.units[id]
		var all := [u]
		all.append_array(u.get("cargo", []))
		for x in all:
			x.startX = u.x
			x.startY = u.y
			x.moved = false
			x.attacked = false
	# Phases 1–2 retain their existing shared-round behavior.
	var ordered: Array = s.players.duplicate()
	ordered.sort_custom(func(a, b): return str(a.id) < str(b.id))
	var resolution_order: Array = TurnOrder.turn_order(s)
	var action_kinds: Array = ["move", "attack", "raid", "embark", "disembark"]
	var deferred: Dictionary = {}
	var captures: Array = []
	var after_capture: Array = []
	var war_declarations: Array = []

	for p in ordered:
		if not p.alive:
			continue
		if p.rebellion > 0:
			ev.append({"kind": "rebellion", "playerId": p.id, "roundsLeft": p.rebellion})
			snap.call()

	# Faza 1: Tikinti, arasdirma, diplomatiya ve ordu cixarma (hami ucun birinci isleyir)
	# After a ruler's death (rebellion) only the army on the map still obeys: apply_order refuses the rest (LEADERLESS_KINDS).
	for p in ordered:
		if not p.alive:
			continue
		for o in orders.get(p.id, []):
			if action_kinds.has(o.kind):
				continue
			if o.kind == "capture":
				captures.append({"p": p, "o": o})
				continue
			if o.kind == "declareWar":
				war_declarations.append({"p": p, "o": o})
				continue
			var before: int = ev.size()
			apply_order(s, p, o, ev)
			if ev.size() > before and ev[ev.size() - 1].kind == "fail" and o.kind == "train":
				ev.resize(before)
				if not deferred.has(p.id):
					deferred[p.id] = []
				deferred[p.id].append(o)
			elif ev.size() > before and ev[ev.size() - 1].kind == "fail":
				# May need a city taken this round (tikinti zəbt olunan şəhərdə): tried again after the captures
				ev.resize(before)
				after_capture.append({"p": p, "o": o})
			elif ev.size() > before and ev[ev.size() - 1].kind != "fail":
				snap.call()

	# Müharibə elanları eyni vaxtda həll olunur: qarşılıqlı elan bir dəfə işlənir.
	# The conformance fixture also includes reciprocal declarations to guard this parity.
	# Kanonik təşəbbüskar TS/Godot hadisə ardıcıllığını giriş sırasından asılı etmir.
	var war_groups := {}
	for item in war_declarations:
		var target_id: String = str(item.o.target)
		var a: String = str(item.p.id) if str(item.p.id) < target_id else target_id
		var b: String = target_id if str(item.p.id) < target_id else str(item.p.id)
		var key := a + "|" + b
		if not war_groups.has(key):
			war_groups[key] = []
		war_groups[key].append(item)
	var war_keys: Array = war_groups.keys()
	war_keys.sort()
	for key in war_keys:
		var group: Array = war_groups[key]
		group.sort_custom(func(x, y): return str(x.p.id) < str(y.p.id))
		var selected: Dictionary = group[0]
		var before: int = ev.size()
		apply_order(s, selected.p, selected.o, ev)
		if ev.size() > before and ev[ev.size() - 1].kind != "fail":
			snap.call()

	# Attacks are aimed at tiles: where each unit stands now, before any army has moved (see _strike).
	var aim := {}
	var start_ids := {}
	for u in s.units.values():
		aim[u.id] = [u.x, u.y]
		start_ids[u.id] = true
		for c in u.get("cargo", []):
			start_ids[c.id] = true
	# Orders of a soldier who fell in an earlier ruler's turn simply lapse: that is not a failed order.
	var lapsed := func(o: Dictionary) -> bool:
		var uid = o.get("unitId")
		if uid == null or not start_ids.has(uid) or s.units.has(uid):
			return false
		for u in s.units.values():
			for c in u.get("cargo", []):
				if c.id == uid:
					return false
		return true

	# Replay boundaries are emitted per ruler so the existing replay UI animates each sequence in order.
	for active_player in resolution_order:
		if not active_player.alive:
			continue
		ev.append({"kind": "movementBoundary", "playerId": "", "boundary": "start"})
		snap.call()
		# Vur-qaç (Böyük Hun horse archers, Əfşar Zənburək): a shot ordered before the same unit's own move
		# is fired first, from where the unit stands, as the plan showed it; then the unit rides off.
		var early := {}
		var plist: Array = orders.get(active_player.id, [])
		for i in plist.size():
			var o: Dictionary = plist[i]
			if o.kind != "attack" or lapsed.call(o):
				continue
			var u = s.units.get(o.unitId)
			if u == null or u.owner != active_player.id or u.get("moved", false) or not ((u.type == "horseArcher" and active_player.civId == "greatHuns") or u.type == "zamburak"):
				continue
			var rides_off := false
			for j in range(i + 1, plist.size()):
				if plist[j].kind == "move" and plist[j].get("unitId") == o.unitId:
					rides_off = true
					break
			if not rides_off:
				continue
			early[i] = true
			var before: int = ev.size()
			_strike(s, active_player, o, {u.id: {"unit": u, "hp": u.hp}}, aim, ev, false)
			Rules.update_explored(s, active_player.id)
			if ev.size() > before and ev[ev.size() - 1].kind != "fail":
				snap.call()
		# Faza 2: this player's movement uses the state left by all earlier rulers.
		# This player's movement and combat orders use the current board state.
		var phase_occupancy := {}
		for u in s.units.values():
			phase_occupancy["%d,%d" % [u.x, u.y]] = u
		var movement_intents: Array = []
		var planned_unit_ids := {}
		var later_actions: Array = []
		# İkinci cəhd: oyunçunun öz digər əmrindən asılı olduğu üçün indi alınmayan əmrlər döyüşdən sonra
		# oyunçunun yazdığı sıra ilə bir də sınanır (src/game/turn.ts ilə eyni). "i" – əmrin siyahıdakı yeri.
		var retries: Array = []
		var pend := func(p: Dictionary, o: Dictionary, i: int, text: String, unit_id: String, params = null) -> void:
			var tmp: Array = []
			if unit_id != "":
				_fail_unit(tmp, p, text, unit_id, params)
			else:
				_fail(tmp, p, text, params)
			retries.append({"p": p, "o": o, "i": i, "fail": tmp[0]})
		for p in [active_player]:
			if not p.alive:
				continue
			var acts: Array = []
			for o in orders.get(p.id, []):
				if action_kinds.has(o.kind):
					acts.append(o)
			var retry: Array = deferred.get(p.id, [])
			# Tiles of own units that set out this round count as free for planning a path (zəncirli hərəkət):
			# whether a unit may really step in is decided below, after the leaver has gone.
			var leaving := {}
			for o in acts:
				if o.kind != "move":
					continue
				var lu = s.units.get(o.unitId)
				if lu != null and lu.owner == p.id and not lu.get("fresh", false) and not lu.get("moved", false):
					leaving[int(lu.y) * int(s.width) + int(lu.x)] = true
			var list: Array = orders.get(p.id, [])
			for i in list.size():
				var o: Dictionary = list[i]
				if not action_kinds.has(o.kind) or lapsed.call(o) or early.has(i):
					continue
				if o.kind == "move":
					var u = s.units.get(o.unitId)
					if u == null or u.owner != p.id or u.get("fresh", false) or u.get("moved", false):
						_fail(ev, p, "Vahid hərəkət edə bilmir")
						continue
					if planned_unit_ids.has(u.id):
						_fail_unit(ev, p, "Bu vahid üçün artıq hərəkət əmri verilib", u.id)
						continue
					# A ship told to sail after someone boards it sails once they are aboard (gəmiyə min, sonra üz)
					if Rules.is_naval(u.type):
						var boarded := false
						for j in i:
							if list[j].kind == "embark" and list[j].shipId == u.id:
								boarded = true
								break
						if boarded:
							planned_unit_ids[u.id] = true
							retries.append({"p": p, "o": o, "i": i})
							continue
					var reach := Rules.reachable(s, u, leaving)
					var requested_tile = Rules.tile_at(s, o.x, o.y)
					var blocked_by_war_grace: bool = requested_tile != null and requested_tile.get("owner") != null and Diplomacy.in_war_grace(s, p.id, requested_tile.owner)
					# An enemy now stands on the planned tile (trained there, or a ship built in the port): the move
					# still goes if the tile would be in reach without it — the unit then marches up and strikes.
					var foe_there = phase_occupancy.get("%d,%d" % [o.x, o.y])
					var met_foe := false
					if not blocked_by_war_grace and not reach.has("%d,%d" % [o.x, o.y]) and foe_there != null and foe_there.owner != p.id and Diplomacy.hostile(s, p.id, foe_there.owner):
						var rest: Dictionary = s.units.duplicate()
						rest.erase(foe_there.id)
						var without: Dictionary = s.duplicate()
						without.units = rest
						met_foe = Rules.reachable(without, u, leaving).has("%d,%d" % [o.x, o.y])
					var dest = [o.x, o.y] if not blocked_by_war_grace and (reach.has("%d,%d" % [o.x, o.y]) or met_foe or (phase_occupancy.has("%d,%d" % [o.x, o.y]) and Rules.idist(u.x, u.y, o.x, o.y) <= int(Rules.unit_stats(s, u).range))) else null
					# No silent detour to another tile: the unit stays and the player is told why.
					if dest == null:
						var why := Rules.blocked_why(s, u, o.x, o.y, leaving)
						if blocked_by_war_grace:
							_fail_unit(ev, p, why.text, u.id, why.get("params"))
						else:
							pend.call(p, o, i, why.text, u.id, why.get("params"))
						continue
					planned_unit_ids[u.id] = true
					movement_intents.append({"p": p, "o": o, "i": i, "unit": u, "from": [u.x, u.y], "to": dest})
				elif o.kind == "disembark":
					var ship = s.units.get(o.shipId)
					if ship == null or ship.owner != p.id:
						_fail(ev, p, "Gəmi yoxdur")
						continue
					var cargo: Array = ship.get("cargo", [])
					var cargo_index := -1
					for ci in cargo.size():
						if cargo[ci].id == o.unitId:
							cargo_index = ci
							break
					if cargo_index < 0:
						pend.call(p, o, i, "Bu əsgər gəmidə deyil", "")
						continue
					var unit: Dictionary = cargo[cargo_index]
					var tile = Rules.tile_at(s, o.x, o.y)
					if tile == null or Rules.idist(ship.x, ship.y, o.x, o.y) != 1 or not Rules.can_enter(s, unit, tile):
						pend.call(p, o, i, "Əsgər yalnız gəminin yanındakı quruya düşə bilər", "")
						continue
					if tile.get("owner") != null and Diplomacy.in_war_grace(s, p.id, tile.owner):
						_fail(ev, p, "Müharibə möhləti bitənədək qarşı tərəfin ərazisinə girmək olmaz")
						continue
					if planned_unit_ids.has(unit.id):
						_fail(ev, p, "Bu vahid üçün artıq hərəkət əmri verilib")
						continue
					var key := "%d,%d" % [o.x, o.y]
					if phase_occupancy.has(key):
						if phase_occupancy[key].owner == p.id:
							pend.call(p, o, i, "Sahildəki xana doludur", "")
						else:
							_fail(ev, p, "Sahildəki xana doludur")
						continue
					planned_unit_ids[unit.id] = true
					movement_intents.append({"p": p, "o": o, "i": i, "unit": unit, "from": [ship.x, ship.y], "to": [o.x, o.y], "ship": ship})
				else:
					later_actions.append({"p": p, "o": o, "i": i})
			for o in retry:
				later_actions.append({"p": p, "o": o, "i": -1})
	
		var groups := {}
		var group_keys: Array[String] = []
		for intent in movement_intents:
			var key := "%d,%d" % [intent.to[0], intent.to[1]]
			if not groups.has(key):
				groups[key] = []
				group_keys.append(key)
			groups[key].append(intent)
	
		# A move into a tile whose unit also moves this round waits until that unit has gone.
		var intent_of := {}
		for intent in movement_intents:
			intent_of[intent.unit.id] = intent
		var resolved_ids := {}
		var waiting: Array = []
		var still_on := func(u: Dictionary, key: String) -> bool:
			var now = s.units.get(u.id)
			return now != null and "%d,%d" % [now.x, now.y] == key
		# The reachable tile nearest the enemy, but never one another move of this round still heads for.
		var beside_spot := func(key: String, intent: Dictionary, target: Dictionary):
			var taken := {}
			for other in movement_intents:
				if other.unit.id != intent.unit.id and not resolved_ids.has(other.unit.id):
					taken["%d,%d" % [other.to[0], other.to[1]]] = true
			var best = null
			var bd := 1 << 30
			for k in Rules.reachable(s, intent.unit):
				if k == key or taken.has(k):
					continue
				var xy := _xy(k)
				var d := Rules.idist(xy[0], xy[1], target.x, target.y)
				if d > 0 and d < bd:
					bd = d
					best = xy
			return best
		var resolve_single := func(key: String, intent: Dictionary) -> void:
			resolved_ids[intent.unit.id] = true
			var occ = phase_occupancy.get(key)
			var live = Rules.unit_at(s, int(intent.to[0]), int(intent.to[1]))
			var occupant = occ if occ != null and occ.id != intent.unit.id and still_on.call(occ, key) else (live if live != null and live.id != intent.unit.id else null)
			if occupant != null:
				if not intent.has("ship") and Diplomacy.hostile(s, intent.p.id, occupant.owner):
					# An enemy took the tile first (e.g. trained in its barracks): march up to it and strike.
					# A blow that does not kill leaves the unit beside the enemy, not back where it set out.
					var mu: Dictionary = intent.unit
					if Rules.idist(mu.x, mu.y, occupant.x, occupant.y) > Rules.unit_stats(s, mu).range:
						var spot = beside_spot.call(key, intent, occupant)
						if spot == null:
							_fail_unit(ev, intent.p, "Hədəfə çatmaq olmur", mu.id)
							snap.call()
							return
						_move_unit(s, intent.p, mu, spot[0], spot[1], ev)
						if Rules.idist(mu.x, mu.y, occupant.x, occupant.y) <= Rules.unit_stats(s, mu).range:
							_do_attack(s, intent.p, mu, occupant, ev, false)
					else:
						mu.moved = true
						_do_attack(s, intent.p, mu, occupant, ev, false)
				elif occupant.owner != intent.p.id:
					if intent.has("ship"):
						_fail_unit(ev, intent.p, "Sahildəki xana doludur", intent.unit.id)
					else:
						# whose unit took the tile (often one that moved earlier in the round's order)
						var why := Rules.blocked_why(s, intent.unit, intent.to[0], intent.to[1])
						_fail_unit(ev, intent.p, why.text, intent.unit.id, why.get("params"))
				elif intent.has("ship"):
					pend.call(intent.p, intent.o, intent.i, "Sahildəki xana doludur", "")
				else:
					pend.call(intent.p, intent.o, intent.i, "Xana başqa vahid tərəfindən tutulub", intent.unit.id)
				snap.call()
				return
			if intent.has("ship"):
				var ship: Dictionary = intent.ship
				var cargo: Array = ship.get("cargo", [])
				for i in range(cargo.size() - 1, -1, -1):
					if cargo[i].id == intent.unit.id:
						cargo.remove_at(i)
				if cargo.is_empty():
					ship.erase("cargo")
				intent.unit.x = intent.to[0]
				intent.unit.y = intent.to[1]
				intent.unit.startX = intent.unit.x
				intent.unit.startY = intent.unit.y
				intent.unit.moved = true
				intent.unit.attacked = true
				s.units[intent.unit.id] = intent.unit
				ev.append({"kind": "disembark", "playerId": intent.p.id, "unitId": intent.unit.id, "shipId": ship.id, "x": intent.unit.x, "y": intent.unit.y})
			else:
				_move_unit(s, intent.p, intent.unit, intent.to[0], intent.to[1], ev)
			snap.call()
	
		# Match TypeScript Map insertion order exactly; Dictionary iteration order is
		# not a safe cross-engine ordering contract for replay events.
		for key in group_keys:
			var group: Array = groups[key]
			# One tile holds one unit. Only this ruler moves now, so several moves to one tile are all theirs
			# (the plan let the later one through after an earlier move fell short): the first in the
			# player's own order goes, the others wait for the second try, which finds the tile taken.
			var by_order: Array = group.duplicate()
			by_order.sort_custom(func(a, b): return int(a.i) < int(b.i))
			for k in range(1, by_order.size()):
				var extra: Dictionary = by_order[k]
				resolved_ids[extra.unit.id] = true
				if extra.has("ship"):
					pend.call(extra.p, extra.o, extra.i, "Sahildəki xana doludur", "")
				else:
					pend.call(extra.p, extra.o, extra.i, "Xana başqa vahid tərəfindən tutulub", extra.unit.id)
			var intent: Dictionary = by_order[0]
			var occ = phase_occupancy.get(key)
			if occ != null and occ.id != intent.unit.id and intent_of.has(occ.id) and not resolved_ids.has(occ.id):
				waiting.append({"key": key, "intent": intent})
				continue
			resolve_single.call(key, intent)
		# Waiting moves go once the unit in their way has moved (or failed to). A ring of units that
		# all wait for each other is broken at the first one, which finds its tile still taken.
		while not waiting.is_empty():
			var at := 0
			for i in waiting.size():
				if resolved_ids.has(phase_occupancy[waiting[i].key].id):
					at = i
					break
			var w: Dictionary = waiting[at]
			waiting.remove_at(at)
			resolve_single.call(w.key, w.intent)
	
		# Qalan hücum/qarət/minmə əmrləri bu oyunçunun hərəkətindən sonra icra olunur.
		# This ruler's attack orders use a snapshot taken at the start of their own combat phase.
		# Units killed in an earlier ruler's phase are absent and cannot execute later orders.
		var fight_start := {}
		for uid in s.units:
			fight_start[uid] = {"unit": s.units[uid], "hp": s.units[uid].hp}
		var fighting := {}
		for pl in s.players:
			if pl.alive:
				fighting[pl.id] = true
		for item in later_actions:
			var p: Dictionary = item.p
			if not fighting.has(p.id):
				continue
			if lapsed.call(item.o) and not (item.o.kind == "attack" and fight_start.has(item.o.unitId)):
				continue
			var before: int = ev.size()
			# a unit with its own move order stands where that move put it (or left it): the attack does not walk it
			var walks := true
			if item.o.kind == "attack":
				for e in orders.get(p.id, []):
					if e.kind == "move" and e.get("unitId") == item.o.unitId:
						walks = false
						break
				_strike(s, p, item.o, fight_start, aim, ev, walks)
				Rules.update_explored(s, p.id)
			else:
				apply_order(s, p, item.o, ev)
			if ev.size() > before and ev[ev.size() - 1].kind == "fail" and item.o.kind == "train":
				ev.resize(before)
				after_capture.append(item)
			elif ev.size() > before and ev[ev.size() - 1].kind == "fail" and (item.o.kind != "attack" or not walks):
				# raid / embark may wait for one of the player's own moves (see retries); so does the attack of a
				# unit whose move is still to come
				var f: Dictionary = ev[ev.size() - 1]
				ev.resize(before)
				retries.append({"p": p, "o": item.o, "i": item.i, "fail": f})
			elif ev.size() > before and ev[ev.size() - 1].kind != "fail":
				snap.call()
	
		# İkinci cəhd: oyunçu sırası, sonra oyunçunun öz əmr sırası ilə; bir keçiddə heç nə alınmayanadək
		# təkrarlanır. Fərqli oyunçular eyni xanaya getmək istəyirsə, heç biri getmir.
		var rank := {}
		for k in ordered.size():
			rank[ordered[k].id] = k
		var pending: Array = retries.duplicate()
		pending.sort_custom(func(a, b): return int(rank[a.p.id]) * 100000 + int(a.i) < int(rank[b.p.id]) * 100000 + int(b.i))
		# Only what worked in the player's own plan gets a second try; an order that failed there too fails now.
		var planned_fails := {}
		var in_plan: Array = []
		for r in pending:
			if not r.has("fail"):
				in_plan.append(r)
				continue
			if not planned_fails.has(r.p.id):
				planned_fails[r.p.id] = _fails_in_plan(prev, r.p.id, orders.get(r.p.id, []))
			if not planned_fails[r.p.id].has(int(r.i)):
				in_plan.append(r)
			else:
				ev.append(r.fail)
		pending = in_plan
		var goers := {}
		for r in pending:
			if r.o.kind == "move" or r.o.kind == "disembark":
				var d := "%d,%d" % [r.o.x, r.o.y]
				if not goers.has(d):
					goers[d] = {}
				goers[d][r.p.id] = true
		var kept: Array = []
		for r in pending:
			if (r.o.kind == "move" or r.o.kind == "disembark") and goers["%d,%d" % [r.o.x, r.o.y]].size() >= 2:
				_fail_unit(ev, r.p, "Bu xanaya hərəkət etmək mümkün deyil", r.o.unitId)
			else:
				kept.append(r)
		pending.clear()
		pending.append_array(kept)
		var run_retries := func() -> void:
			var progress := true
			while progress and not pending.is_empty():
				progress = false
				var next: Array = []
				for r in pending:
					if not r.p.alive:
						continue
					var tmp: Array = []
					if r.o.kind == "move":
						# own units whose move comes later in the list, and units trained this round, were not
						# in the way when the player planned this one
						var list: Array = orders.get(r.p.id, [])
						var later := {}
						for v in s.units.values():
							if v.owner == r.p.id and v.get("fresh", false):
								later[int(v.y) * int(s.width) + int(v.x)] = true
						for j in range(int(r.i) + 1, list.size()):
							var e: Dictionary = list[j]
							if e.kind != "move":
								continue
							var v = s.units.get(e.unitId)
							if v != null and v.owner == r.p.id and int(v.x) == int(e.x) and int(v.y) == int(e.y):
								later[int(v.y) * int(s.width) + int(v.x)] = true
						_retry_move(s, r.p, r.o, tmp, later)
					elif r.o.kind == "attack":
						_retry_attack(s, r.p, r.o, tmp)
					else:
						apply_order(s, r.p, r.o, tmp)
					var f = null
					for e in tmp:
						if e.kind == "fail":
							f = e
							break
					if f != null:
						var again: Dictionary = r.duplicate()
						again["fail"] = f
						next.append(again)
					else:
						ev.append_array(tmp)
						snap.call()
						progress = true
				pending.clear()
				pending.append_array(next)
		run_retries.call()
	
		# Faza 4: bu oyunçunun zəbt əmrləri onun hərəkət və döyüşündən sonra yoxlanılır.
		for item in captures:
			var p: Dictionary = item.p
			if p.id != active_player.id or not p.alive or lapsed.call(item.o):
				continue
			var before: int = ev.size()
			apply_order(s, p, item.o, ev)
			if ev.size() > before and ev[ev.size() - 1].kind != "fail":
				snap.call()
	
		# the city taken may have opened the way (its defender is gone): the retries go once more
		run_retries.call()
		for r in pending:
			if r.has("fail") and r.p.alive:
				ev.append(r.fail)
		ev.append({"kind": "movementBoundary", "playerId": "", "boundary": "end"})
		snap.call() # end this ruler's movement, combat and capture sequence

	# Faza 5: alınmayan tikinti/hazırlıq əmrləri zəbtdən sonra bir də sınanır (yeni şəhərdə tikmək üçün).
	for item in after_capture:
		var p: Dictionary = item.p
		if not p.alive:
			continue
		var before: int = ev.size()
		apply_order(s, p, item.o, ev)
		if ev.size() > before and ev[ev.size() - 1].kind != "fail":
			snap.call()
	_end_of_round(s, ev)
	for pl in s.players:
		Rules.update_explored(s, pl.id)
	_record_round_stats(prev, s, ev)
	# every way a ship moves (sailing, a retry, refloating, expulsion) leaves its passengers beside it
	var ship_ids: Array = s.units.keys()
	ship_ids.sort()
	for id in ship_ids:
		_sync_cargo(s.units[id])
	s.lastEvents = ev
	snap.call()
	return s


static func _ensure_stats(s: Dictionary, pid: String) -> Dictionary:
	var p = Rules.find_player(s, pid)
	if p == null:
		return {}
	if not p.has("stats"):
		p.stats = {"earned": {"food": 0, "wood": 0, "stone": 0, "gold": 0}, "spent": {"food": 0, "wood": 0, "stone": 0, "gold": 0}, "trainedByType": {}, "unitsTrained": 0, "unitsKilled": 0, "unitsLost": 0, "buildingsBuilt": 0, "citiesCaptured": 0, "peakCities": 0, "techsCount": 0}
	return p.stats


static func _spend_resources(p: Dictionary, cost: Dictionary) -> void:
	Rules.pay(p.resources, cost)
	if not p.has("stats"):
		p.stats = {"earned": {"food": 0, "wood": 0, "stone": 0, "gold": 0}, "spent": {"food": 0, "wood": 0, "stone": 0, "gold": 0}, "trainedByType": {}, "unitsTrained": 0, "unitsKilled": 0, "unitsLost": 0, "buildingsBuilt": 0, "citiesCaptured": 0, "peakCities": 0, "techsCount": 0}
	for key in ["food", "wood", "stone", "gold"]:
		p.stats.spent[key] = int(p.stats.spent.get(key, 0)) + int(cost.get(key, 0))


static func _record_round_stats(before: Dictionary, after: Dictionary, events: Array) -> void:
	var old_units := {}
	var new_units := {}
	for u in before.units.values():
		old_units[u.id] = u
		for cargo in u.get("cargo", []):
			old_units[cargo.id] = cargo
	for u in after.units.values():
		new_units[u.id] = u
		for cargo in u.get("cargo", []):
			new_units[cargo.id] = cargo
	for p in after.players:
		var player_stats := _ensure_stats(after, p.id)
		var old = Rules.find_player(before, p.id)
		if old != null:
			for key in ["food", "wood", "stone", "gold"]:
				var spent_before: int = int(old.get("stats", {}).get("spent", {}).get(key, 0))
				var spent_this_round: int = int(player_stats.spent.get(key, 0)) - spent_before
				var delta: int = int(p.resources.get(key, 0)) - int(old.resources.get(key, 0))
				player_stats.earned[key] = int(player_stats.earned.get(key, 0)) + maxi(0, delta + spent_this_round)
		var city_count := 0
		for c in after.cities.values():
			if c.owner == p.id:
				city_count += 1
		player_stats.peakCities = maxi(int(player_stats.get("peakCities", 0)), city_count)
		player_stats.techsCount = p.techs.size()
	for id in old_units:
		var u: Dictionary = old_units[id]
		if not new_units.has(id) and u.type != "king" and u.type != "commander":
			var loss_stats := _ensure_stats(after, u.owner)
			loss_stats.unitsLost = int(loss_stats.get("unitsLost", 0)) + 1
	for e in events:
		match e.kind:
			"train":
				var unit = new_units.get(e.unitId)
				if unit != null:
					var stats := _ensure_stats(after, e.playerId)
					stats.unitsTrained = int(stats.get("unitsTrained", 0)) + 1
					stats.trainedByType[unit.type] = int(stats.trainedByType.get(unit.type, 0)) + 1
			"attack":
				var target = old_units.get(e.targetId)
				if e.get("killed", false) and target != null and target.type != "king" and target.type != "commander":
					var killer := _ensure_stats(after, e.playerId)
					killer.unitsKilled = int(killer.get("unitsKilled", 0)) + 1
				if e.get("attackerDied", false):
					var attacker = old_units.get(e.unitId)
					# Kings and commanders are heroes, not soldier kills.
					if attacker != null and attacker.type != "king" and attacker.type != "commander":
						var defender := _ensure_stats(after, String(e.get("targetOwner", target.owner if target != null else "")))
						defender.unitsKilled = int(defender.get("unitsKilled", 0)) + 1
			"capture":
				var capture_stats := _ensure_stats(after, e.playerId)
				capture_stats.citiesCaptured = int(capture_stats.get("citiesCaptured", 0)) + 1
			"build", "upgrade":
				var build_stats := _ensure_stats(after, e.playerId)
				build_stats.buildingsBuilt = int(build_stats.get("buildingsBuilt", 0)) + 1


static func refloat_ships(s: Dictionary) -> void:
	for id in s.units.keys():
		if not s.units.has(id):
			continue
		var u: Dictionary = s.units[id]
		if not Rules.is_naval(u.type):
			continue
		var here = Rules.tile_at(s, u.x, u.y)
		if here != null and not Rules.is_land(here) and not here.get("road", false):
			continue
		var best = null
		var bd := INF
		for t in s.tiles:
			if Rules.is_land(t) or t.get("road", false) or Rules.unit_at(s, t.x, t.y) != null:
				continue
			var d := Rules.idist(u.x, u.y, t.x, t.y)
			if d < bd:
				bd = d
				best = t
		if best != null:
			u.x = best.x
			u.y = best.y
		else:
			_kill_unit(s, u, [])


static func _fail(ev: Array, p: Dictionary, text: String, params = null) -> void:
	if params != null:
		ev.append({"kind": "fail", "playerId": p.id, "text": text, "params": params})
	else:
		ev.append({"kind": "fail", "playerId": p.id, "text": text})


## A failed order of one unit: the screen marks that unit after the round
static func _fail_unit(ev: Array, p: Dictionary, text: String, unit_id: String, params = null) -> void:
	if params != null:
		ev.append({"kind": "fail", "playerId": p.id, "text": text, "params": params, "unitId": unit_id})
	else:
		ev.append({"kind": "fail", "playerId": p.id, "text": text, "unitId": unit_id})


static func apply_order(s: Dictionary, p: Dictionary, o: Dictionary, ev: Array) -> void:
	_apply_inner(s, p, o, ev)
	Rules.update_explored(s, p.id)


static func _xy(k: String) -> Array:
	var parts := k.split(",")
	return [int(parts[0]), int(parts[1])]


## Between a ruler's death and his return only the soldiers, ships and commanders left on the map take orders: they walk,
## sail, board and land, and fight. No capture, training, building, research, raid or diplomacy (Ramil, 2026-12-22).
const LEADERLESS_KINDS := ["move", "attack", "embark", "disembark"]


static func _apply_inner(s: Dictionary, p: Dictionary, o: Dictionary, ev: Array) -> void:
	if p.rebellion > 0 and not LEADERLESS_KINDS.has(o.kind):
		return _fail(ev, p, "Hökmdarın ölüb! {n} tur sonra sağalacaq. O vaxta qədər yalnız hərəkət və hücum etmək olar.", {"n": int(p.rebellion)})
	match o.kind:
		"move":
			var u = s.units.get(o.unitId)
			if u == null or u.owner != p.id or u.fresh or u.moved:
				return _fail(ev, p, "Vahid hərəkət edə bilmir")
			var occ = Rules.unit_at(s, o.x, o.y)
			if occ != null and occ.owner != p.id and Diplomacy.hostile(s, p.id, occ.owner):
				return _do_attack(s, p, u, occ, ev, true)
			var reach := Rules.reachable(s, u)
			if not reach.has("%d,%d" % [o.x, o.y]):
				var best = null
				var bd := Rules.idist(u.x, u.y, o.x, o.y)
				for k in reach:
					var xy := _xy(k)
					var d := Rules.idist(xy[0], xy[1], o.x, o.y)
					if d < bd:
						bd = d
						best = xy
				if best == null:
					return _fail(ev, p, "Yol bağlıdır")
				_move_unit(s, p, u, best[0], best[1], ev)
				_mark_short(ev, "blocked")
				return
			_move_unit(s, p, u, o.x, o.y, ev)
		"attack":
			var u = s.units.get(o.unitId)
			var target = s.units.get(o.targetId)
			if u == null or u.owner != p.id or u.fresh or u.attacked:
				return _fail(ev, p, "Hücum mümkün deyil")
			if target == null:
				return _fail(ev, p, "Hədəf artıq yoxdur")
			_do_attack(s, p, u, target, ev, true)
		"capture":
			var u = s.units.get(o.unitId)
			if u == null or u.owner != p.id or u.get("moved", false) or u.get("attacked", false):
				return _fail(ev, p, "Tutmaq mümkün deyil")
			var t: Dictionary = Rules.tile_at(s, u.x, u.y)
			var c = s.cities[t.cityId] if t.get("cityId") else null
			if c == null or c.get("owner") == p.id:
				return _fail(ev, p, "Burada tutulacaq kənd yoxdur")
			if not Diplomacy.hostile(s, p.id, c.get("owner")):
				return _fail(ev, p, "Bu dövlətlə sülh var — şəhərini tutmaq üçün əvvəl müharibə elan et")
			var stayed: bool = u.startX == u.x and u.startY == u.y and not u.fresh
			if not stayed:
				return _fail(ev, p, "Tutmaq üçün əsgər bir tur orada dayanmalıdır (gəldiyi tur tuta bilməz)")
			_capture_city(s, p, c, ev)
			u.moved = true
			u.attacked = true
		"train":
			var c = s.cities.get(o.cityId)
			if c == null or c.get("owner") != p.id:
				return _fail(ev, p, "Şəhər sənin deyil")
			var naval := Rules.is_naval(o.unitType)
			var need: int = Data.units.shipPortLevel.get(o.unitType, 1)
			var port = Rules.free_port(s, c, need) if naval else null
			if naval and port == null:
				if need > 1:
					return _fail(ev, p, "{city}: bu gəmi üçün liman {n}-ci səviyyədə olmalıdır", {"city": c.name, "n": str(need)})
				return _fail(ev, p, "{city}: boş liman yoxdur — dəniz kənarında liman tik", {"city": c.name})
			var is_militia: bool = o.unitType == "militia"
			var bar = Rules.free_barracks(s, c, Rules.unit_barracks_level(o.unitType, p.civId, p.get("ruler"))) if (not naval and not is_militia) else null
			if not naval and is_militia and Rules.unit_at(s, c.x, c.y) != null:
				return _fail(ev, p, "{city}: şəhər xanası doludur", {"city": c.name})
			if not naval and not is_militia:
				var b_lvl := Rules.city_barracks_level(s, c.id)
				var need_b := Rules.unit_barracks_level(o.unitType, p.civId, p.get("ruler"))
				if b_lvl == 0:
					return _fail(ev, p, "{city}: bu şəhərin qışlası yoxdur – ordu üçün Qışla tik", {"city": c.name})
				if b_lvl < need_b:
					return _fail(ev, p, "{city}: bu vahid üçün Qışla {n}-ci səviyyədə olmalıdır", {"city": c.name, "n": str(need_b)})
				if bar == null:
					return _fail(ev, p, "{city}: boş qışla yoxdur – əsgəri qışladan çək və ya yeni qışla tik", {"city": c.name})
			if not Rules.trainable_units(s, p, c).has(o.unitType):
				return _fail(ev, p, "Bu vahid açılmayıb")
			var room: bool = Rules.can_train_ship(s, p.id) if naval else Rules.can_train_soldier(s, p.id)
			if not room:
				return _fail(ev, p, "Gəmi limiti doludur — limanın səviyyəsi qədər gəmi yeri var" if naval else "Əsgər limiti doludur — şəhərləri böyüt və ya kənd tut")
			var cost := Rules.unit_cost(p, o.unitType)
			if not Rules.can_afford(p.resources, cost):
				return _fail(ev, p, "Resurs çatmır")
			_spend_resources(p, cost)
			var sx: int = port.x if port != null else (bar.x if bar != null else c.x)
			var sy: int = port.y if port != null else (bar.y if bar != null else c.y)
			var u: Dictionary = spawn_unit(s, p, o.unitType, sx, sy)
			if p.civId == "prussia" and Rules.foot().has(o.unitType):
				u.fresh = false
			ev.append({"kind": "train", "playerId": p.id, "unitId": u.id, "cityId": c.id})
		"trainVillager":
			var c = s.cities.get(o.cityId)
			if c == null or c.get("owner") != p.id:
				return _fail(ev, p, "Şəhər sənin deyil")
			if not Rules.can_train_villager(s, p.id):
				return _fail(ev, p, "Kəndli limiti doludur — şəhərləri böyüt və ya kənd tut")
			var vc: Dictionary = Data.units.villagerCost
			if not Rules.can_afford(p.resources, vc):
				return _fail(ev, p, "Ət çatmır")
			_spend_resources(p, vc)
			p.villagers += 1
			ev.append({"kind": "trainVillager", "playerId": p.id, "cityId": c.id})
		"build":
			var t = Rules.tile_at(s, o.x, o.y)
			if t == null or not Rules.buildable_here(s, p, t).has(o.building):
				return _fail(ev, p, "Burada tikmək olmaz")
			var cost := Rules.building_cost(p, o.building)
			if not Rules.can_afford(p.resources, cost):
				return _fail(ev, p, "Resurs çatmır")
			_spend_resources(p, cost)
			if o.building == "road":
				t.road = true
			elif o.building == "walls":
				s.cities[t.cityId].walls = true
			else:
				t.building = {"type": o.building, "growIn": Data.num("farmGrowTurns") if o.building == "farm" else 0, "worked": false, "level": 1}
				var c = s.cities[t.ownerCity] if t.get("ownerCity") else null
				if c != null:
					_grow_city(s, p, c, 2 if o.building == "farm" and p.techs.has("granary") else 1, ev)
			ev.append({"kind": "build", "playerId": p.id, "x": t.x, "y": t.y, "building": o.building})
		"assign":
			var t = Rules.tile_at(s, o.x, o.y)
			var b = t.get("building") if t != null else null
			if t == null or b == null or t.get("owner") != p.id or not Rules.is_workplace(b.type):
				return _fail(ev, p, "Burada kəndli işləyə bilməz")
			if b.worked == o.on:
				return _fail(ev, p, "Burada artıq kəndli işləyir" if o.on else "Burada kəndli yoxdur")
			if o.on and Rules.free_villagers(s, p.id) <= 0:
				return _fail(ev, p, "İmperiyada boş kəndli yoxdur — şəhərləri böyüt və ya kənd tut")
			b.worked = o.on
			ev.append({"kind": "assign", "playerId": p.id, "x": t.x, "y": t.y, "on": o.on})
		"upgrade":
			var t = Rules.tile_at(s, o.x, o.y)
			if t == null:
				return _fail(ev, p, "Burada bina yoxdur")
			var why = Rules.upgrade_blocker_info(p, t)
			if why != null:
				return _fail(ev, p, why.text, why.get("params"))
			var cost: Dictionary = Rules.upgrade_cost(p, t)
			if not Rules.can_afford(p.resources, cost):
				return _fail(ev, p, "Resurs çatmır")
			_spend_resources(p, cost)
			var b: Dictionary = t.building
			b.level = b.get("level", 1) + 1
			# TENGRI_UPGRADE_HP_BUMP
			if b.get("hp") != null:
				var _prev_b: Dictionary = b.duplicate()
				_prev_b["level"] = maxi(1, int(b.get("level", 2)) - 1)
				var _prev_max: int = Rules.building_max_hp(_prev_b)
				var _next_max: int = Rules.building_max_hp(b)
				b["hp"] = mini(_next_max, int(b.hp) + maxi(0, _next_max - _prev_max))
			ev.append({"kind": "upgrade", "playerId": p.id, "x": t.x, "y": t.y, "level": b.level})
			var c = s.cities[t.ownerCity] if t.get("ownerCity") else null
			if c != null and c.get("owner") == p.id:
				_grow_city(s, p, c, 1, ev)
		"upgradeShip":
			var u = s.units.get(o.unitId)
			if u == null or u.owner != p.id:
				return _fail(ev, p, "Gəmi tapılmadı")
			if u.moved or u.attacked:
				return _fail(ev, p, "Bu tur gəmi artıq hərəkət edib")
			var info := Rules.ship_upgrade_info(s, u)
			if info.has("text"):
				return _fail(ev, p, info.text, info.get("params"))
			if not Rules.can_afford(p.resources, info.cost):
				return _fail(ev, p, "Resurs çatmır")
			_spend_resources(p, info.cost)
			var share := float(u.hp) / float(Rules.unit_stats(s, u).hp)
			u.type = info.to
			var mx: int = Rules.unit_stats(s, u).hp
			u.hp = mx if p.civId == "russia" else maxi(1, JS.jround(mx * share))
			u.moved = true
			u.attacked = true
			ev.append({"kind": "upgradeShip", "playerId": p.id, "unitId": u.id, "to": info.to})
		"embark":
			var u = s.units.get(o.unitId)
			var ship = s.units.get(o.shipId)
			if u == null or u.owner != p.id or u.fresh or u.moved:
				return _fail(ev, p, "Bu əsgər indi gəmiyə minə bilməz")
			if Rules.is_naval(u.type):
				return _fail(ev, p, "Gəmi gəmiyə minmir")
			if ship == null or ship.owner != p.id or not Rules.is_naval(ship.type):
				return _fail(ev, p, "Gəmi yoxdur")
			if Rules.idist(u.x, u.y, ship.x, ship.y) > 1:
				return _fail(ev, p, "Gəmi yanında deyil")
			if Rules.cargo_room(ship) <= 0:
				return _fail(ev, p, "Gəmidə yer yoxdur")
			s.units.erase(u.id)
			u.x = ship.x
			u.y = ship.y
			u.moved = true
			u.attacked = true
			if not ship.has("cargo"):
				ship.cargo = []
			ship.cargo.append(u)
			ev.append({"kind": "embark", "playerId": p.id, "unitId": u.id, "shipId": ship.id})
		"disembark":
			var ship = s.units.get(o.shipId)
			if ship == null or ship.owner != p.id:
				return _fail(ev, p, "Gəmi yoxdur")
			var cargo: Array = ship.get("cargo", [])
			var i := -1
			for k in cargo.size():
				if cargo[k].id == o.unitId:
					i = k
					break
			if i < 0:
				return _fail(ev, p, "Bu əsgər gəmidə deyil")
			var t = Rules.tile_at(s, o.x, o.y)
			var u: Dictionary = cargo[i]
			if t == null or Rules.idist(ship.x, ship.y, o.x, o.y) != 1 or not Rules.can_enter(s, u, t):
				return _fail(ev, p, "Əsgər yalnız gəminin yanındakı quruya düşə bilər")
			if t.get("owner") != null and Diplomacy.in_war_grace(s, p.id, t.owner):
				return _fail(ev, p, "Müharibə möhləti bitənədək qarşı tərəfin ərazisinə girmək olmaz")
			if Rules.unit_at(s, o.x, o.y) != null:
				return _fail(ev, p, "Sahildəki xana doludur")
			cargo.remove_at(i)
			if cargo.is_empty():
				ship.erase("cargo")
			u.x = t.x
			u.y = t.y
			u.startX = t.x
			u.startY = t.y
			u.moved = true
			u.attacked = true
			s.units[u.id] = u
			ev.append({"kind": "disembark", "playerId": p.id, "unitId": u.id, "shipId": ship.id, "x": t.x, "y": t.y})
		"offer":
			var to = Rules.find_player(s, o.to)
			if to == null or not to.alive or to.id == p.id:
				return _fail(ev, p, "Bu oyunçuya təklif göndərmək olmaz")
			if not p.get("met", []).has(to.id):
				return _fail(ev, p, "Bu dövlətlə hələ qarşılaşmamısan")
			if s.get("diplomacyMode") == "noAlliance":
				return _fail(ev, p, "İttifaqsız modda təklif göndərmək olmur")
			if not Data.has_tech(p.techs, p.civId, "embassy"):
				return _fail(ev, p, 'Təklif göndərmək üçün "Elçilik" araşdırması lazımdır')
			var treaty = o.get("treaty")
			if treaty == "alliance" and not Data.has_tech(p.techs, p.civId, "covenant"):
				return _fail(ev, p, 'İttifaq təklifi üçün "Andlaşma" araşdırması lazımdır')
			if treaty == "alliance" and s.get("teamMode", false):
				return _fail(ev, p, "İttifaq modunda ittifaqlar oyunun əvvəlində qurulur")
			var give := _clean_deal(o.get("give"))
			var want := _clean_deal(o.get("want"))
			if treaty == null and Diplomacy.deal_empty(give) and Diplomacy.deal_empty(want):
				return _fail(ev, p, "Təklif boşdur")
			var rel := Diplomacy.relation(s, p.id, to.id)
			var demand: bool = o.get("demand", false)
			if demand:
				if treaty != null or not Diplomacy.deal_empty(give) or Diplomacy.deal_empty(want):
					return _fail(ev, p, "Tələbdə yalnız istədiyini yaz")
				if rel == "alliance":
					return _fail(ev, p, "Müttəfiqdən tələb etmək olmaz")
				if Diplomacy.power(s, p.id) < Diplomacy.power(s, to.id) * Diplomacy.DEMAND_RATIO:
					return _fail(ev, p, "Tələb etmək üçün ordun ondan ən azı 1,5 qat güclü olmalıdır")
			if treaty == "peace" and rel != "war":
				return _fail(ev, p, "Bu dövlətlə onsuz da sülh var")
			if treaty == "alliance" and rel == "alliance":
				return _fail(ev, p, "Onsuz da müttəfiqsiniz")
			if treaty == "alliance" and rel == "war":
				return _fail(ev, p, "İttifaqdan əvvəl sülh bağlamaq lazımdır")
			var why = Diplomacy.deal_blocker(s, p.id, give)
			if why != null:
				return _fail(ev, p, why.text, why.get("params"))
			for id in want.get("cities", []):
				var wc = s.cities.get(id)
				if wc == null or wc.get("owner") != to.id or wc.isCapital:
					return _fail(ev, p, "Bu şəhəri istəmək olmaz")
			if not Diplomacy.has_offer_room(s, p.id, to.id):
				return _fail(ev, p, "Bu oyunçuya artıq təklif göndərmisən — cavab gözlə")
			var offer_id := Rules.new_id(s, "o")
			var d := Diplomacy.dip(s)
			# what is offered is set aside now, so the other side can always accept (returned if it fails)
			for k in ["food", "wood", "stone", "gold"]:
				var amount: int = int(give.get(k, 0))
				p.resources[k] -= amount
				var stats := _ensure_stats(s, p.id)
				stats.spent[k] = int(stats.spent.get(k, 0)) + amount
			var offer := {"id": offer_id, "from": p.id, "to": to.id, "give": give, "want": want, "round": s.round, "paid": true}
			if treaty != null:
				offer.treaty = treaty
			if demand:
				offer.demand = true
			d.offers.append(offer)
			if d.get("lastOffer") == null:
				d.lastOffer = {}
			d.lastOffer[p.id + ">" + to.id] = s.round
			ev.append({"kind": "offer", "playerId": p.id, "to": to.id, "offerId": offer_id})
		"respond":
			var offer = null
			var d = s.get("diplomacy")
			if d != null:
				for x in d.offers:
					if x.id == o.offerId and x.to == p.id:
						offer = x
						break
			if offer == null:
				return _fail(ev, p, "Bu təklif artıq yoxdur")
			Diplomacy.remove_offer(s, offer.id)
			_answer_offer(s, offer, o.accept, ev)
		"gift":
			var to = Rules.find_player(s, o.to)
			if to == null or not to.alive or to.id == p.id:
				return _fail(ev, p, "Bu oyunçuya hədiyyə göndərmək olmaz")
			var team: bool = p.get("team") != null and p.get("team") == to.get("team")
			if Diplomacy.relation(s, p.id, to.id) != "alliance" and not team:
				return _fail(ev, p, "Hədiyyə yalnız müttəfiqə göndərilir")
			var give := _clean_deal(o.get("give"))
			if Diplomacy.deal_empty(give):
				return _fail(ev, p, "Hədiyyə boşdur")
			var why = Diplomacy.deal_blocker(s, p.id, give)
			if why != null:
				return _fail(ev, p, why.text, why.get("params"))
			Diplomacy._hand(s, p, to, give)
			ev.append({"kind": "gift", "playerId": p.id, "to": to.id, "text": Diplomacy.deal_text(s, give)})
		"declareWar":
			var t = Rules.find_player(s, o.target)
			if t == null or not t.alive or t.id == p.id:
				return _fail(ev, p, "Belə oyunçu yoxdur")
			if Diplomacy.relation(s, p.id, t.id) == "war":
				return _fail(ev, p, "Onsuz da müharibədəsiniz")
			if p.get("team") != null and p.get("team") == t.get("team"):
				return _fail(ev, p, "Komanda yoldaşına müharibə elan etmək olmaz")
			var _was_peace: bool = Diplomacy.relation(s, p.id, t.id) != "war"
			Diplomacy.set_relation(s, p.id, t.id, "war")
			if _was_peace:
				if not s.has("diplomacy") or s.diplomacy == null:
					s["diplomacy"] = {"relations": {}, "since": {}, "offers": []}
				if not s.diplomacy.has("warGrace"):
					s.diplomacy["warGrace"] = {}
				s.diplomacy["warGrace"][Diplomacy.key(p.id, t.id)] = int(s.round) + Diplomacy.WAR_GRACE_ROUNDS
				ev.append({"kind": "notice", "playerId": t.id, "text": "{who} sülh/ittifaqı pozdu — müharibə {n} tur sonra başlayacaq.", "params": {"who": p.name, "n": Diplomacy.WAR_GRACE_ROUNDS}})
				ev.append({"kind": "notice", "playerId": p.id, "text": "{who} ilə müharibə {n} tur sonra başlayacaq.", "params": {"who": t.name, "n": Diplomacy.WAR_GRACE_ROUNDS}})
				_expel_war_units(s, p, t, ev)
			var d := Diplomacy.dip(s)
			var between := func(x): return (x.from == p.id and x.to == t.id) or (x.from == t.id and x.to == p.id)
			for x in d.offers:
				if between.call(x):
					Diplomacy.refund_offer(s, x)
			d.offers = d.offers.filter(func(x): return not between.call(x))
			ev.append({"kind": "war", "playerId": p.id, "target": t.id})
		"raid":
			var u = s.units.get(o.unitId)
			if u == null or u.owner != p.id or u.fresh or u.attacked:
				return _fail(ev, p, "Hücum mümkün deyil")
			var t = Rules.tile_at(s, o.x, o.y)
			var b = t.get("building") if t != null else null
			if t == null or (b == null and not t.get("road", false)) or not t.get("owner"):
				return _fail(ev, p, "Burada vurulacaq bina yoxdur")
			if not Diplomacy.hostile(s, p.id, t.owner):
				return _fail(ev, p, "Bu dövlətlə sülh/ittifaq var — əvvəl müharibə elan et")
			var can := Rules.raid_targets(s, u, o.x, o.y)
			if can.is_empty():
				return _fail(ev, p, "Hədəf uzaqdadır" if Rules.unit_stats(s, u).range >= 2 else "Binanı yandırmaq üçün onun xanasında dayanmaq lazımdır")
			if not can.has(o.target):
				return _fail(ev, p, "Burada kəndli yoxdur" if o.target == "villager" else "Bunu buradan vurmaq olmaz")
			var owner := Rules.player(s, t.owner)
			u.attacked = true
			u.moved = true
			if o.target == "road":
				# tear up the road / burn the bridge: nobody stands on a bridge that is struck (raid_targets)
				var bridge := Rules.is_bridge(t)
				var rdamage := Rules.road_damage(s, u, t)
				var rhp := Rules.road_hp(t) - rdamage
				var rdestroyed := rhp <= 0
				if rdestroyed:
					t.erase("road")
					t.erase("roadHp")
				else:
					t.roadHp = rhp
				if p.civId == "europeanHuns":
					p.resources.gold += 2
				var re := {"kind": "raid", "playerId": p.id, "unitId": u.id, "x": t.x, "y": t.y, "target": "road", "building": "road", "damage": rdamage, "destroyed": rdestroyed, "tileOwner": owner.id}
				if bridge:
					re.bridge = true
				ev.append(re)
				return
			if o.target == "villager":
				b.worked = false
				owner.villagers = maxi(0, owner.villagers - 1)
				ev.append({"kind": "raid", "playerId": p.id, "unitId": u.id, "x": t.x, "y": t.y, "target": "villager", "building": b.type, "damage": 0, "destroyed": false, "tileOwner": owner.id})
				return
			var damage := Rules.raid_damage(s, u, b)
			var hp := Rules.building_hp(b) - damage
			var destroyed := hp <= 0
			var growth_lost := 0
			var lost_in = null
			if destroyed:
				t.erase("building")
				var c = s.cities[t.ownerCity] if t.get("ownerCity") else null
				if c != null and c.get("owner") == owner.id:
					growth_lost = b.get("level", 1)
					c.pop -= growth_lost
					lost_in = c.id
			else:
				b.hp = hp
			if p.civId == "europeanHuns":
				p.resources.gold += 2
			if p.civId == "mongols":
				var y := Rules.building_yield(owner, b.type, b.get("level", 1))
				for k in y:
					p.resources[k] += y[k]
			var e := {"kind": "raid", "playerId": p.id, "unitId": u.id, "x": t.x, "y": t.y, "target": "building", "building": b.type, "damage": damage, "destroyed": destroyed, "tileOwner": owner.id}
			if lost_in != null:
				e.cityId = lost_in
				e.growthLost = growth_lost
			ev.append(e)
		"exchange":
			if Rules.markets_of(s, p.id).is_empty():
				return _fail(ev, p, "Mübadilə üçün bazar lazımdır")
			var give_k = o.get("give")
			var get_k = o.get("get")
			if not Rules.RES.has(give_k) or not Rules.RES.has(get_k) or give_k == get_k:
				return _fail(ev, p, "Belə mübadilə olmaz")
			var rate := Rules.exchange_rate(p)
			if p.resources[give_k] < rate:
				return _fail(ev, p, "Resurs çatmır")
			p.resources[give_k] -= rate
			var stats := _ensure_stats(s, p.id)
			stats.spent[give_k] = int(stats.spent.get(give_k, 0)) + rate
			p.resources[get_k] += 1
		"repair":
			var t = Rules.tile_at(s, o.x, o.y)
			var b = t.get("building") if t != null else null
			if t == null or (b == null and not t.get("road", false)) or t.get("owner") != p.id:
				return _fail(ev, p, "Burada bina yoxdur")
			# the building and the road / bridge on this tile are mended together
			var cost = Rules.tile_repair_cost(t)
			if cost == null:
				return _fail(ev, p, "Bina salamatdır")
			var occ = Rules.unit_at(s, t.x, t.y)
			if occ != null and occ.owner != p.id and Diplomacy.hostile(s, occ.owner, p.id):
				return _fail(ev, p, "Düşmən binanın üstündədir — əvvəl onu qov")
			if not Rules.can_afford(p.resources, cost):
				return _fail(ev, p, "Resurs çatmır")
			_spend_resources(p, cost)
			if b != null:
				b.erase("hp")
			t.erase("roadHp")
		"demolish":
			var t = Rules.tile_at(s, o.x, o.y)
			var b = t.get("building") if t != null else null
			if t == null or b == null or t.get("owner") != p.id:
				return _fail(ev, p, "Burada sənin binan yoxdur")
			# tearing down is never free: half of what it cost to build
			var dcost := Rules.demolish_cost(b)
			if not Rules.can_afford(p.resources, dcost):
				return _fail(ev, p, "Resurs çatmır")
			_spend_resources(p, dcost)
			# like a burned building: the villager goes back to the pool; the city loses 1 growth per level
			t.erase("building")
			# meyvə and heyvan are used up with the building; a gold seam, fish and pearls stay where they are
			if not Rules.kept_on_demolish(t.get("resource")):
				t.erase("resource")
			var c = s.cities.get(t.ownerCity) if t.get("ownerCity") != null else null
			var e := {"kind": "demolish", "playerId": p.id, "x": t.x, "y": t.y, "building": b.type}
			if c != null and c.owner == p.id:
				var lost: int = int(b.get("level", 1))
				c.pop -= lost
				e.cityId = c.id
				e.growthLost = lost
			ev.append(e)
		"clearForest":
			var t = Rules.tile_at(s, o.x, o.y)
			if t == null or not Rules.can_clear_forest(p, t):
				return _fail(ev, p, "Burada qırılacaq meşən yoxdur")
			var occ = Rules.unit_at(s, t.x, t.y)
			if occ != null and occ.owner != p.id and Diplomacy.hostile(s, occ.owner, p.id):
				return _fail(ev, p, "Düşmən meşədədir — əvvəl onu qov")
			var fcost := Rules.clear_forest_cost()
			if not Rules.can_afford(p.resources, fcost):
				return _fail(ev, p, "Resurs çatmır")
			_spend_resources(p, fcost)
			# open field now: the game in it (heyvan) is gone with the trees; a road through it stays
			t.terrain = "field"
			if t.get("resource") == "animal":
				t.erase("resource")
			ev.append({"kind": "clearForest", "playerId": p.id, "x": t.x, "y": t.y})
		"research":
			var mode = s.get("diplomacyMode", "")
			var fork = Data.locked_by(p.techs, p.civId, o.techId, mode)
			if fork != null:
				return _fail(ev, p, 'Bu yol bağlanıb — seçimin: "{tech}"', {"tech": "@tech:" + fork})
			if not Rules.available_techs(p, mode).has(o.techId):
				return _fail(ev, p, "Bu araşdırma açıq deyil")
			var cost := Data.tech_cost(Data.all_techs[o.techId], Rules.cities_of(s, p.id).size(), p.civId, p.techs, mode)
			if p.resources.gold < cost:
				return _fail(ev, p, "Qızıl çatmır")
			p.resources.gold -= cost
			var stats := _ensure_stats(s, p.id)
			stats.spent.gold = int(stats.spent.get("gold", 0)) + cost
			p.techs.append(o.techId)
			ev.append({"kind": "research", "playerId": p.id, "techId": o.techId})


static func _clean_deal(d) -> Dictionary:
	var out := {}
	if d == null:
		d = {}
	for k in ["food", "wood", "stone", "gold"]:
		var v = d.get(k, 0)
		var n := floori(float(v)) if (v is int or v is float) else 0
		if n > 0:
			out[k] = mini(n, 999)
	var cities := []
	if d.get("cities") is Array:
		for c in d.cities:
			if c is String and not cities.has(c):
				cities.append(c)
		cities = cities.slice(0, 5)
	if cities.size():
		out.cities = cities
	return out


static func _answer_offer(s: Dictionary, offer: Dictionary, accept: bool, ev: Array) -> void:
	var text := "%s ⇄ %s" % [Diplomacy.deal_text(s, offer.give), Diplomacy.deal_text(s, offer.want)]
	if not accept:
		Diplomacy.refund_offer(s, offer)
		var e := {"kind": "deal", "playerId": offer.to, "from": offer.from, "accepted": false, "text": text}
		if offer.get("treaty") != null:
			e.treaty = offer.treaty
		if offer.get("demand", false):
			e.demand = true
		ev.append(e)
		# a refused ultimatum is war
		if offer.get("demand", false) and Diplomacy.relation(s, offer.from, offer.to) != "war":
			Diplomacy.set_relation(s, offer.from, offer.to, "war")
			ev.append({"kind": "war", "playerId": offer.from, "target": offer.to})
		return
	var why = Diplomacy.execute_offer(s, offer)
	if why != null:
		Diplomacy.refund_offer(s, offer)
		var params: Dictionary = why.get("params", {}).duplicate()
		params.why = "@t:" + why.text
		ev.append({"kind": "fail", "playerId": offer.to, "text": "Razılaşma baş tutmadı: {why}", "params": params})
		return
	var e2 := {"kind": "deal", "playerId": offer.to, "from": offer.from, "accepted": true, "text": text}
	if offer.get("treaty") != null:
		e2.treaty = offer.treaty
	ev.append(e2)


# Keep expulsion deterministic so both clients resolve the same nearest legal tile.
static func _expel_war_units(s: Dictionary, a: Dictionary, b: Dictionary, ev: Array) -> void:
	for pair in [[a, b], [b, a]]:
		var owner: Dictionary = pair[0]
		var foreign: Dictionary = pair[1]
		var ids: Array = s.units.keys()
		ids.sort()
		for id in ids:
			if not s.units.has(id):
				continue
			var u: Dictionary = s.units[id]
			var here = Rules.tile_at(s, u.x, u.y)
			if u.owner != owner.id or here == null or here.get("owner") != foreign.id:
				continue
			var candidates := [[], []]
			for tile in s.tiles:
				if Rules.unit_at(s, tile.x, tile.y) != null or not Rules.can_enter(s, u, tile):
					continue
				if tile.get("owner") == owner.id:
					candidates[0].append(tile)
				elif tile.get("owner") == null:
					candidates[1].append(tile)
			var destination = null
			for group in candidates:
				group.sort_custom(func(x, y):
					var dx := Rules.idist(u.x, u.y, x.x, x.y)
					var dy := Rules.idist(u.x, u.y, y.x, y.y)
					if dx == dy:
						return x.y < y.y if x.y != y.y else x.x < y.x
					return dx < dy)
				if not group.is_empty():
					destination = group[0]
					break
			if destination == null:
				continue
			var old := [u.x, u.y]
			u.x = destination.x
			u.y = destination.y
			u.startX = u.x
			u.startY = u.y
			u.moved = true
			ev.append({"kind": "move", "playerId": owner.id, "unitId": u.id, "from": old, "to": [u.x, u.y]})


## The last event, a move that stopped on the way: the screen tells the player why (turn.ts markShort)
static func _mark_short(ev: Array, why: String) -> void:
	if ev.size() and ev[ev.size() - 1].kind == "move":
		ev[ev.size() - 1].short = why


static func _move_unit(s: Dictionary, p: Dictionary, u: Dictionary, x: int, y: int, ev: Array) -> void:
	ev.append({"kind": "move", "playerId": p.id, "unitId": u.id, "from": [u.x, u.y], "to": [x, y]})
	u.x = x
	u.y = y
	u.moved = true
	_sync_cargo(u)


## Passengers stand where their ship stands (TypeScript: syncCargo)
static func _sync_cargo(ship: Dictionary) -> void:
	for c in ship.get("cargo", []):
		c.x = ship.x
		c.y = ship.y


## An attack order in this ruler's combat phase (see resolve_round): a unit that stood when the fight
## began strikes with the strength it had then, even if it has fallen since.
## Indexes of the orders that fail in the player's own plan (what the plan on screen shows them)
static func _fails_in_plan(prev: Dictionary, pid: String, list: Array) -> Dictionary:
	var s := clone(prev)
	for id in s.units:
		var u: Dictionary = s.units[id]
		u.startX = u.x
		u.startY = u.y
		u.moved = false
		u.attacked = false
	var p = Rules.find_player(s, pid)
	var out := {}
	for i in list.size():
		var ev := []
		apply_order(s, p, list[i], ev)
		for e in ev:
			if e.kind == "fail":
				out[i] = true
				break
	return out


## A move tried again after the fight: only to a free tile on a free path – no detour, no fight
static func _retry_move(s: Dictionary, p: Dictionary, o: Dictionary, ev: Array, later: Dictionary) -> void:
	var u = s.units.get(o.unitId)
	if u == null or u.owner != p.id or u.get("fresh", false) or u.get("moved", false):
		_fail(ev, p, "Vahid hərəkət edə bilmir")
		return
	var t = Rules.tile_at(s, o.x, o.y)
	var there = Rules.unit_at(s, o.x, o.y)
	var grace: bool = t != null and t.get("owner") != null and Diplomacy.in_war_grace(s, p.id, t.owner)
	if there != null and there.owner == p.id and not grace:
		_fail_unit(ev, p, "Xana başqa vahid tərəfindən tutulub", u.id)
		return
	if grace or there != null or not Rules.reachable(s, u, later).has("%d,%d" % [o.x, o.y]):
		# say what closed the way: a truce, a rival unit (often one that moved earlier in the round's order), the distance
		var why := Rules.blocked_why(s, u, o.x, o.y, later)
		_fail_unit(ev, p, why.text, u.id, why.get("params"))
		return
	_move_unit(s, p, u, o.x, o.y, ev)
	Rules.update_explored(s, p.id)


## The blow falls on the tile aimed at: whichever enemy stands there now is hit; if they have all gone,
## the order is carried out on an empty tile ("miss").
## The second try of an attack whose unit had its own move: it strikes from where it stands now, without walking
static func _retry_attack(s: Dictionary, p: Dictionary, o: Dictionary, ev: Array) -> void:
	var u = s.units.get(o.unitId)
	if u == null or u.owner != p.id or u.get("fresh", false) or u.get("attacked", false):
		_fail(ev, p, "Hücum mümkün deyil")
		return
	var target = s.units.get(o.targetId)
	if target == null:
		_fail(ev, p, "Hədəf artıq yoxdur")
		return
	_do_attack(s, p, u, target, ev, false)
	Rules.update_explored(s, p.id)


static func _strike(s: Dictionary, p: Dictionary, o: Dictionary, start: Dictionary, aim: Dictionary, ev: Array, walks := true) -> void:
	var was = start.get(o.unitId)
	var live = s.units.get(o.unitId)
	var u = live
	if u == null and was != null and was.unit.owner == p.id:
		u = was.unit
	if u == null or u.owner != p.id or u.fresh or u.attacked:
		return _fail(ev, p, "Hücum mümkün deyil")
	var at = [int(o.x), int(o.y)] if o.get("x") != null and o.get("y") != null else aim.get(o.targetId)
	if at == null:
		return _fail(ev, p, "Hədəf artıq yoxdur")
	var target = Rules.unit_at(s, at[0], at[1])
	if target == null or (target.id != o.targetId and not Diplomacy.hostile(s, p.id, target.owner)):
		if live == null or (target != null and target.owner == p.id):
			return
		ev.append({"kind": "miss", "playerId": p.id, "unitId": u.id, "x": at[0], "y": at[1]})
		return
	_do_attack(s, p, u, target, ev, walks, {"hp": was.hp, "fallen": live == null} if was != null else {})


## Walk to the reachable tile closest to x, y (never onto it). Returns the distance left, -1 if there is no way.
static func _approach(s: Dictionary, p: Dictionary, u: Dictionary, x: int, y: int, ev: Array) -> int:
	var best = null
	var bd := 1 << 30
	for k in Rules.reachable(s, u):
		var xy := _xy(k)
		var d := Rules.idist(xy[0], xy[1], x, y)
		if d > 0 and d < bd:
			bd = d
			best = xy
	if best == null:
		return -1
	_move_unit(s, p, u, best[0], best[1], ev)
	return bd


static func _do_attack(s: Dictionary, p: Dictionary, u: Dictionary, target: Dictionary, ev: Array, allow_approach: bool, strength := {}) -> void:
	var fallen: bool = strength.get("fallen", false)
	if target.owner == p.id:
		return _fail(ev, p, "Öz vahidinə hücum olmaz")
	if not Diplomacy.hostile(s, p.id, target.owner):
		return _fail(ev, p, "Bu dövlətlə sülh/ittifaq var — əvvəl müharibə elan et")
	var rng: int = Rules.unit_stats(s, u).range
	if Rules.idist(u.x, u.y, target.x, target.y) > rng:
		if not allow_approach or u.moved or fallen:
			return _fail_unit(ev, p, "Hədəf uzaqdadır", u.id)
		var left := _approach(s, p, u, target.x, target.y, ev)
		if left < 0:
			return _fail(ev, p, "Hədəfə çatmaq olmur")
		if left > rng:
			_mark_short(ev, "far")
			return
	if u.type == "teppo" and u.moved:
		return _fail(ev, p, "Teppo hərəkət etdiyi tur atəş aça bilmir")
	# the strength from the start of the fight (a blow taken since does not weaken this one)
	var own_hp = u.hp
	if strength.has("hp"):
		u.hp = strength.hp
	var c := Rules.preview_combat(s, u, target)
	u.hp = own_hp
	var damage: int = c.damage
	var retaliation: int = c.retaliation
	# Böyük Hun horse archer and Əfşar Zənburək (vur-qaç): not moved yet → may still move after shooting
	var skirmish: bool = ((u.type == "horseArcher" and p.civId == "greatHuns") or u.type == "zamburak") and not u.moved
	target.hp -= damage
	if Rules.WHISTLING.has(u.type) and p.techs.has("whistlingArrow"):
		target.slowedRound = s.round + 1
	var killed: bool = target.hp <= 0
	var attacker_died := false
	if not killed and not fallen:
		u.hp -= retaliation
		attacker_died = u.hp <= 0
	u.attacked = true
	if not skirmish:
		u.moved = true
	var hit := {"kind": "attack", "playerId": p.id, "unitId": u.id, "targetId": target.id, "damage": damage, "retaliation": 0 if killed or fallen else retaliation, "killed": killed, "attackerDied": attacker_died, "targetOwner": target.owner}
	if fallen:
		hit["fallen"] = true
	ev.append(hit)
	if killed:
		var tx: int = target.x
		var ty: int = target.y
		_kill_unit(s, target, ev, p.id)
		if rng == 1 and not fallen and Rules.unit_at(s, tx, ty) == null and Rules.tile_at(s, tx, ty) != null and _reachable_or_adjacent(s, u, tx, ty):
			_move_unit(s, p, u, tx, ty, ev)
	if attacker_died:
		_kill_unit(s, u, ev, target.owner)


static func _reachable_or_adjacent(s: Dictionary, u: Dictionary, x: int, y: int) -> bool:
	var t: Dictionary = Rules.tile_at(s, x, y)
	var naval: bool = Rules.unit_stats(s, u).get("naval", false)
	var ok: bool
	if naval:
		ok = (t.terrain == "water" or t.terrain == "ocean") and not t.get("road", false)
	else:
		ok = (t.terrain != "water" and t.terrain != "ocean") or (t.terrain == "water" and t.get("road", false))
	if ok and not naval and t.terrain == "mountain" and not t.get("cityId") and not Rules.can_climb(s, u, t):
		return false
	return ok and Rules.idist(u.x, u.y, x, y) == 1


## by: the player whose soldier struck the blow (shown as "… killed by …")
static func _kill_unit(s: Dictionary, u: Dictionary, ev: Array, by := "") -> void:
	s.units.erase(u.id)
	for c in u.get("cargo", []):
		_kill_unit(s, c, ev, by)
	if u.type == "king":
		var p := Rules.player(s, u.owner)
		p.rebellion = Rules.rebellion_rounds(p) + 1
		var died := {"kind": "kingDied", "playerId": p.id}
		if by != "":
			died["by"] = by
		ev.append(died)


static func spawn_unit(s: Dictionary, p: Dictionary, type: String, x: int, y: int, name = null) -> Dictionary:
	var id := Rules.new_id(s, "u")
	var u := {"id": id, "owner": p.id, "type": type, "x": x, "y": y, "hp": 0, "startX": x, "startY": y, "moved": true, "attacked": true, "fresh": true}
	if name != null:
		u.name = name
	u.hp = Rules.unit_stats(s, u).hp
	s.units[id] = u
	return u


static func _capture_city(s: Dictionary, p: Dictionary, c: Dictionary, ev: Array) -> void:
	var from = c.get("owner")
	var was_capital: bool = c.isCapital
	var civ: Dictionary = Data.civs[p.civId]
	if from == null:
		var used := {}
		for id in s.cities:
			used[s.cities[id].name] = true
		for n in civ.cityNames:
			if not used.has(n):
				c.name = n
				break
		p.resources.gold += civ.get("villageReward", 2)
	else:
		p.resources.gold += civ.get("conquestLoot", 0)
		Rules.player(s, from).lastLostTo = p.id
	Rules.set_city_owner(s, c, p.id)
	ev.append({"kind": "capture", "playerId": p.id, "cityId": c.id, "from": from})
	if from != null and was_capital:
		var nxt = Rules.strongest_city(s, from)
		if nxt != null:
			nxt.isCapital = true


static func _grow_city(s: Dictionary, p: Dictionary, c: Dictionary, amount: int, ev: Array) -> void:
	c.pop += amount
	var extra := 1 if p.civId == "prussia" else 0
	while c.pop >= c.level + 1 + extra:
		c.pop -= c.level + 1 + extra
		c.level += 1
		Rules.claim_territory(s, c)
		ev.append({"kind": "levelUp", "playerId": p.id, "cityId": c.id, "level": c.level})
		if c.level >= Data.num("commanderLevel"):
			c.commanderGiven = true
			_give_commander(s, p, c, ev)


## Big city -> a commander (no name: just "Sərkərdə"). Commanders never revive.
static func _give_commander(s: Dictionary, p: Dictionary, c: Dictionary, ev: Array) -> void:
	p.commandersUsed = int(p.commandersUsed) + 1
	var home = Rules.tile_at(s, c.x, c.y)
	var occ = Rules.unit_at(s, c.x, c.y)
	if occ != null and occ.owner == p.id:
		for t in Rules.neighbors(s, c.x, c.y):
			if Rules.unit_at(s, t.x, t.y) == null and Rules.can_enter(s, occ, t):
				ev.append({"kind": "move", "playerId": p.id, "unitId": occ.id, "from": [occ.x, occ.y], "to": [t.x, t.y]})
				occ.x = t.x
				occ.y = t.y
				occ.startX = t.x
				occ.startY = t.y
				break
	var cands := [home]
	cands.append_array(Rules.neighbors(s, c.x, c.y))
	var spot = null
	for t in cands:
		if t.terrain != "water" and t.terrain != "ocean" and Rules.unit_at(s, t.x, t.y) == null:
			spot = t
			break
	if spot == null:
		return
	var u := spawn_unit(s, p, "commander", spot.x, spot.y)
	ev.append({"kind": "commander", "playerId": p.id, "unitId": u.id})


static func _end_of_round(s: Dictionary, ev: Array) -> void:
	for id in s.units:
		var u: Dictionary = s.units[id]
		if not u.moved and not u.attacked and not u.fresh:
			var t: Dictionary = Rules.tile_at(s, u.x, u.y)
			var in_own_city: bool = t.get("cityId") and s.cities[t.cityId].get("owner") == u.owner
			var shaman := 2 if Rules.player(s, u.owner).techs.has("shaman") else 0
			var st := Rules.unit_stats(s, u)
			var dock := 2 if st.get("naval", false) and t.get("owner") == u.owner and Rules.port_level(t) >= 2 else 0
			var heal := 4 if in_own_city else (3 if t.get("owner") == u.owner else 2)
			u.hp = mini(st.hp, u.hp + heal + shaman + dock)
		u.fresh = false
		for c in u.get("cargo", []):
			c.fresh = false

	# damaged buildings, roads and bridges mend when no enemy stands on them
	for t in s.tiles:
		var b = t.get("building")
		var hurt: bool = b != null and b.get("hp") != null
		if not hurt and t.get("roadHp") == null:
			continue
		var occ = Rules.unit_at(s, t.x, t.y)
		if occ != null and t.get("owner") and occ.owner != t.owner and Diplomacy.hostile(s, occ.owner, t.owner):
			continue
		if hurt:
			b.hp = mini(Rules.building_max_hp(b), b.hp + 2)
			if b.hp >= Rules.building_max_hp(b):
				b.erase("hp")
		if t.get("roadHp") != null:
			if t.get("road", false):
				t.roadHp = mini(Rules.road_max_hp(t), int(t.roadHp) + 2)
			if not t.get("road", false) or t.roadHp >= Rules.road_max_hp(t):
				t.erase("roadHp")

	if s.get("diplomacy") != null:
		for o in s.diplomacy.offers.duplicate():
			var to = Rules.find_player(s, o.to)
			var late := 1 if Rules.player(s, o.from).civId == "timurid" else 0
			if to == null or not TurnOrder.is_bot(to) or o.round + late != s.round:
				continue
			Diplomacy.remove_offer(s, o.id)
			_answer_offer(s, o, Diplomacy.ai_accepts(s, o), ev)

	for p in s.players:
		var extra := -Rules.free_villagers(s, p.id)
		var worked := Rules.worked_buildings(s, p.id)
		worked.reverse()
		for t in worked:
			if extra <= 0:
				break
			t.building.worked = false
			extra -= 1

	var income_mult := 1.0
	for dd in Data.game.difficulties:
		if dd.id == s.get("difficulty", "normal"):
			income_mult = dd.income
	for p in s.players:
		if not p.alive:
			continue
		if p.rebellion > 0:
			p.rebellion -= 1
			if p.rebellion == 0:
				_respawn_king(s, p, ev)
			continue
		var inc := Rules.player_income(s, p)
		var mult: float = income_mult if p.isAI else 1.0
		for k in ["food", "wood", "stone", "gold"]:
			p.resources[k] += JS.jround(inc[k] * mult)
	for t in s.tiles:
		var b = t.get("building")
		if b != null and b.growIn > 0 and t.get("owner") and Rules.player(s, t.owner).rebellion == 0:
			b.growIn -= 1

	for p in s.players:
		if not p.alive:
			continue
		if Rules.cities_of(s, p.id).is_empty():
			p.alive = false
			if p.get("lastLostTo") != null:
				p.eliminatedBy = p.lastLostTo
			p.eliminatedRound = s.round
			TurnOrder.drop(s, p.id)
			for u in Rules.units_of(s, p.id):
				s.units.erase(u.id)
			var e := {"kind": "eliminated", "playerId": p.id}
			if p.get("lastLostTo") != null:
				e.by = p.lastLostTo
			ev.append(e)
	Diplomacy.expire_offers(s)
	_check_win(s)
	s.round += 1


static func _check_win(s: Dictionary) -> void:
	var alive: Array = s.players.filter(func(p): return p.alive)
	var by_score := func() -> Array:
		var a: Array = alive.duplicate()
		JS.stable_sort(a, func(x, y): return Rules.score(s, y.id) - Rules.score(s, x.id))
		return a
	var with_allies := func(id: String) -> Array:
		var out := [id]
		for p in alive:
			if p.id != id and Diplomacy.relation(s, id, p.id) == "alliance":
				out.append(p.id)
		return out
	var one_bloc := true
	for a in alive:
		for b in alive:
			if a != b and Diplomacy.relation(s, a.id, b.id) != "alliance":
				one_bloc = false
	if alive.size() <= 1 or one_bloc:
		s.over = true
		var bs: Array = by_score.call()
		if bs.size():
			s.winner = bs[0].id
		s.winners = alive.map(func(p): return p.id)
		return
	var limit: int = s.get("scoreLimit", 0)
	if s.get("winMode") == "score" and limit > 0:
		var top: Dictionary = by_score.call()[0]
		if Rules.score(s, top.id) >= limit:
			s.over = true
			s.winner = top.id
			s.winners = with_allies.call(top.id)
			return
	if s.round >= s.maxRounds:
		s.over = true
		s.winner = by_score.call()[0].id
		s.winners = with_allies.call(s.winner)


static func _respawn_king(s: Dictionary, p: Dictionary, ev: Array) -> void:
	var cap = null
	for c in Rules.cities_of(s, p.id):
		if c.isCapital:
			cap = c
			break
	if cap == null:
		cap = Rules.strongest_city(s, p.id)
		if cap == null:
			return
		for c in Rules.cities_of(s, p.id):
			c.isCapital = false
		cap.isCapital = true
	var cands := [Rules.tile_at(s, cap.x, cap.y)]
	cands.append_array(Rules.neighbors(s, cap.x, cap.y))
	var spot = null
	for t in cands:
		if t.terrain != "water" and t.terrain != "ocean" and Rules.unit_at(s, t.x, t.y) == null:
			spot = t
			break
	if spot == null:
		p.rebellion = 1
		return
	var name: String = Data.rulers[p.civId].az[p.ruler] if p.get("ruler") != null else Data.civs[p.civId].king
	var u := spawn_unit(s, p, "king", spot.x, spot.y, name)
	u.fresh = false
	ev.append({"kind": "kingReturns", "playerId": p.id, "cityId": cap.id})


static func _next_fallback_city_name(s: Dictionary, civ_city_names: Array) -> String:
	var used := {}
	for cc in s.cities.values():
		used[str(cc.get("name", ""))] = true
	for nm in civ_city_names:
		if not used.has(str(nm)):
			return str(nm)
	for pre in ["Yeni ", "Şərqi ", "Qərbi ", "Yuxarı ", "Aşağı ", "Böyük ", "Kiçik ", "Qala "]:
		for nm in civ_city_names:
			var cand: String = pre + str(nm)
			if not used.has(cand):
				return cand
	var base: String = str(civ_city_names[0]) if civ_city_names.size() > 0 else "Şəhər"
	return "%s %d" % [base, s.cities.size() + 1]

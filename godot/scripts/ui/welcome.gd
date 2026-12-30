extends RefCounted
## A new player's first tap on «Yeni oyun» or «Onlayn»: first the gift (the account's starter chest, opened in
## the store), then the lesson, so that nobody stands before an empty map without knowing how to play.
## Signed out: «Yeni oyun» offers the gift with an account and «Sonra» goes straight to the lesson; «Onlayn»
## needs an account anyway, so it opens the sign-up form. Once per device; an account that has played before
## (level 2 and up, its gift taken) goes where it was going.
## Used with preload("res://scripts/ui/welcome.gd"): home.gd, account.gd, store_screen.gd.
const Tg := preload("res://scripts/ui/tg.gd")

## the way gift → lesson is on (the store opens the chest by itself, the sign-up form leads to the store)
static var active := false
## only the gift, no lesson after it: an account that has played before but never opened its starter chest
static var gift := false
## the gift was put on the screen by itself once in this run
static var _shown := false
## the offer lies over the home screen
static var offered := false
## where the tap wanted to go: "setup" or "online"
static var then := "setup"


## Nothing was played on this device yet
static func fresh() -> bool:
	return not App.has_seen("welcome") and not App.has_seen("tutorial_done") and not App.has_seen("first_ai_game") \
			and App.ai_games_done() == 0 and App.load_save() == null


static func _gift_waits() -> bool:
	var st = Store.wallet.get("starter")
	return st is Dictionary and bool(st.get("available", false))


## The account was played before (on another phone): no lesson for it
static func _veteran() -> bool:
	return not Store.wallet.is_empty() and not _gift_waits() and int(Store.wallet.get("level", 1)) > 1


## The tap on the home screen: true = the welcome took it
static func begin(home: Control, u: float, target: String) -> bool:
	if not fresh() or (Net.logged_in() and _veteran()):
		return false
	then = target
	active = true
	if Net.logged_in():
		StoreScreen.return_to_scene = "home"
		App.go("store")
	elif target == "online":
		_sign_up()
	else:
		offer(home, u)
	return true


## The home screen opened: an account with its starter chest still closed gets it on the screen at once, and
## someone new without an account sees the offer. Once per run; not over the rules window
static func greet(home: Control, u: float) -> void:
	if _shown or not home.is_inside_tree() or home.get_tree().root.has_node("PrivacyAsk") or home.has_node("WelcomeGift"):
		return
	if Net.logged_in():
		if not _gift_waits():
			return
		_shown = true
		active = fresh()
		gift = not active
		then = "setup"
		StoreScreen.return_to_scene = "home"
		App.go("store")
	elif fresh():
		_shown = true
		active = true
		then = "setup"
		offer(home, u)


static func _sign_up() -> void:
	offered = false
	StoreScreen.return_to_scene = "home"
	AccountScreen.return_to_scene = "store"
	AccountScreen.login_notice = "Hədiyyəni götürmək üçün hesab aç. Hesabın varsa, «Daxil ol»-a keç."
	AccountScreen.start_mode = "signup"
	App.go("account")


## Signed out, against the computer: the gift with an account, or the lesson at once
static func offer(home: Control, u: float) -> void:
	if not home.is_inside_tree() or home.has_node("WelcomeGift"):
		return
	offered = true
	var cover := Tg.veil(home, false)
	cover.name = "WelcomeGift"
	var v := Tg.window(cover, u)
	var pic := Tg.pic(UiKit.art("tg_chest_standard"), Vector2(200, 150) * u)
	pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(pic)
	v.add_child(Tg.mid(I18n.t("Başlanğıc hədiyyən hazırdır!"), 23.0, u, Tg.LIGHT_GOLD, Tg.TITLE))
	var p := Tg.para(I18n.t("Hesab aç və hədiyyəni götür. Sonra qısa təlimdə oynamağı öyrənəcəksən."), 18.0, u)
	p.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(p)
	var take := Tg.button(I18n.t("Hədiyyəni götür"), _sign_up, true, u, 58.0)
	take.name = "TakeGift"
	v.add_child(take)
	var later := Tg.button(I18n.t("Sonra"), lesson, false, u, 50.0)
	later.name = "Later"
	v.add_child(later)
	# Android's Back closes the window and stays on the home screen
	var x := Tg.close_x(cover, Vector2(cover.size.x - 54.0 * u, 10.0 * u), u, func():
		active = false
		offered = false
		cover.queue_free())
	x.name = "Close"
	if not x.is_in_group(UiKit.BACK_CLOSES):
		x.add_to_group(UiKit.BACK_CLOSES)


## The store has the account's wallet: is there a gift to open? Otherwise on to the lesson (or, for an account
## that has played before, to where the tap was going)
static func gift_ready() -> bool:
	if _gift_waits():
		return true
	if gift:
		gift = false
		return false
	if _veteran():
		active = false
		App.seen_once("welcome")
		if then == "setup":
			Setup.mode = "ai"
		App.go(then)
	else:
		lesson()
	return false


static func lesson() -> void:
	offered = false
	gift = false
	active = false
	App.seen_once("welcome")
	App.start_tutorial()

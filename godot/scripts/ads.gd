extends Node
## Autoload "Ads": rewarded videos (Google AdMob) on the Android phone app. Nothing else: no banners,
## no ads that open by themselves (privacy policy, section 10). PC, Mac, web and itch.io builds have no
## ads (Layout.has_ads()), and an Android build without the AdMob plugin (the debug APK, which is not
## a Gradle build) says "not in this version" from the store screen.
##
## Qut is never credited by the app: AdMob's server calls our server (/api/ads/ssv) when the video was
## watched to its end, with the account id we put in the server-side verification options
## (custom_data). The app only refreshes the wallet afterwards.
##
## Setup: the AdMob app id is in project.godot (admob/general/android/app_id), the rewarded ad unit
## in shared/store.json (qut.video.adUnit.android). Empty ad unit = Google's test unit.

## Google's sample rewarded unit for Android: always fills with test ads, never pays
const TEST_UNIT := "ca-app-pub-3940256099942544/5224354917"
const SINGLETON := "PoingGodotAdMob"

var _ready_sdk := false
var _ad: RewardedAd
var _loading := false
var _show_when_loaded := false
var _rewarded := false
var _account_id := ""

var _load_cb := RewardedAdLoadCallback.new()
var _content_cb := FullScreenContentCallback.new()
var _reward_cb := OnUserEarnedRewardListener.new()


func _ready() -> void:
	if not available():
		return
	_load_cb.on_ad_loaded = _on_loaded
	_load_cb.on_ad_failed_to_load = _on_load_failed
	_content_cb.on_ad_dismissed_full_screen_content = _on_dismissed
	# the steps of a rewarded video for the admin analytics (Net.track sends nothing unless the server collects)
	_content_cb.on_ad_impression = func() -> void:
		Net.track("ad_impression", {"unit": _unit()})
	_content_cb.on_ad_failed_to_show_full_screen_content = func(e: AdError) -> void:
		Net.track("ad_show_failed", {"unit": _unit(), "code": e.code if e != null else -1})
		_drop_ad()
		Store.message.emit(I18n.t("Video göstərilmədi, sonra yenə yoxla"))
	_reward_cb.on_user_earned_reward = func(_item: RewardedItem) -> void:
		_rewarded = true
		Net.track("ad_rewarded_complete", {"unit": _unit()})
	# the privacy policy's promise for every request: the user may be under the age of consent
	var req := _request_settings()
	var conf := RequestConfiguration.new()
	if bool(req.get("tagForUnderAgeOfConsent", true)):
		conf.tag_for_under_age_of_consent = RequestConfiguration.TagForUnderAgeOfConsent.TRUE
	conf.max_ad_content_rating = RequestConfiguration.MAX_AD_CONTENT_RATING_T
	MobileAds.set_request_configuration(conf)
	var done := OnInitializationCompleteListener.new()
	done.on_initialization_complete = func(_s: InitializationStatus) -> void:
		_ready_sdk = true
		_preload()
	MobileAds.initialize(done)


## True only in a phone build that carries the AdMob plugin
func available() -> bool:
	return Layout.has_ads() and Engine.has_singleton(SINGLETON)


## The store's "Watch" button. Shows a loaded video, or loads one and shows it when it arrives.
func show_rewarded(_request: Dictionary = {}) -> void:
	if not available():
		Store.message.emit(I18n.t("Video reklamlar bu versiyada hələ yoxdur"))
		return
	if not Net.logged_in():
		Store.login_required.emit()
		return
	if _account_id == "":
		await _fetch_account_id()
		if _account_id == "":
			Store.message.emit(I18n.t("Serverə qoşulmaq olmadı"))
			return
	if _ad != null:
		_show()
		return
	_show_when_loaded = true
	Store.message.emit(I18n.t("Video yüklənir…"))
	_preload()


func _show() -> void:
	_rewarded = false
	_show_when_loaded = false
	var ssv := ServerSideVerificationOptions.new()
	ssv.custom_data = _account_id
	ssv.user_id = _account_id
	_ad.set_server_side_verification_options(ssv)
	Net.track("ad_rewarded_start", {"unit": _unit()})
	_ad.show(_reward_cb)


func _preload() -> void:
	if not _ready_sdk or _loading or _ad != null:
		return
	_loading = true
	var r := AdRequest.new()
	var req := _request_settings()
	# non-personalised for everyone, US restricted data processing (store.json qut.video.adRequest)
	if int(req.get("npa", 1)) == 1:
		r.extras["npa"] = "1"
	if int(req.get("rdp", 1)) == 1:
		r.extras["rdp"] = 1
	Net.track("ad_request", {"unit": _unit()})
	RewardedAdLoader.new().load(_unit(), r, _load_cb)


func _on_loaded(ad: RewardedAd) -> void:
	_loading = false
	_ad = ad
	_ad.full_screen_content_callback = _content_cb
	Net.track("ad_loaded", {"unit": _unit()})
	# AdMob's own estimate of what this impression earned (shown apart from the AdMob report, never as revenue)
	_ad.on_ad_paid = func(v: AdValue) -> void:
		Net.track("ad_paid", {"unit": _unit(), "valueMicros": v.value_micros, "currency": v.currency_code, "precision": v.precision})
	if _show_when_loaded:
		_show()


func _on_load_failed(e: LoadAdError) -> void:
	_loading = false
	Net.track("ad_load_failed", {"unit": _unit(), "code": e.code if e != null else -1})
	if _show_when_loaded:
		_show_when_loaded = false
		Store.message.emit(I18n.t("Hazırda video yoxdur, bir az sonra yoxla"))


func _on_dismissed() -> void:
	Net.track("ad_dismissed", {"unit": _unit(), "rewarded": 1 if _rewarded else 0})
	_drop_ad()
	if _rewarded:
		Store.message.emit(I18n.t("Sağ ol! Qut bir neçə saniyəyə hesabına yazılır"))
		# the server is paid by AdMob's callback, a moment after the video ends
		for wait in [2.0, 5.0, 10.0]:
			await get_tree().create_timer(wait).timeout
			Store.load_wallet()
	_preload()


func _drop_ad() -> void:
	if _ad != null:
		_ad.destroy()
	_ad = null


func _fetch_account_id() -> void:
	var r: Dictionary = await Net.call_api("GET", "/api/me")
	if r.ok and r.data is Dictionary:
		_account_id = str(r.data.get("id", ""))


func _unit() -> String:
	var u = Store.data.get("qut", {}).get("video", {}).get("adUnit", {})
	var id := str(u.get("android", "")) if u is Dictionary else ""
	return id if id.begins_with("ca-app-pub-") else TEST_UNIT


func _request_settings() -> Dictionary:
	var d = Store.data.get("qut", {}).get("video", {}).get("adRequest", {})
	return d if d is Dictionary else {}

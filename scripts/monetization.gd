extends Node
## Real-money shop (Google Play Billing) + ads (AdMob).
##
## IMPORTANT / HONEST STATUS:
## This is ready-to-connect code, NOT live money yet.
## - Play Billing works only after the app is uploaded to Google Play Console
##   with the products below created there, and the GodotGooglePlayBilling
##   Android plugin is added (see addons/README.md).
## - AdMob works only after an AdMob account/app is created, real ad unit IDs
##   replace the Google TEST ids below, and the AdMob Android plugin is added.
## Until then every purchase/ad call safely reports "not connected yet"
## instead of pretending a payment happened.

signal purchase_finished(product_id: String, ok: bool, message: String)
signal rewarded_ad_finished(ok: bool, message: String)

# Product IDs - create these EXACT ids in Play Console > Monetize > Products.
const PRODUCTS := {
	"gems_100": {"title": "100 Gems", "price_hint": "$0.99", "gems": 100},
	"gems_550": {"title": "550 Gems", "price_hint": "$4.99", "gems": 550},
	"gems_1400": {"title": "1,400 Gems", "price_hint": "$9.99", "gems": 1400},
	"vip_no_ads": {"title": "VIP - No Ads Forever", "price_hint": "$4.99", "gems": 0},
	"all_characters": {"title": "Unlock All Characters", "price_hint": "$6.99", "gems": 0},
	"starter_pack": {"title": "Starter Pack: 300 Gems + Shield", "price_hint": "$2.99", "gems": 300},
}

# Google TEST ad unit ids. Replace with Miryam's real AdMob ids before release.
const ADMOB_APP_ID := "ca-app-pub-3940256099942544~3347511713" # TEST app id
const BANNER_AD_UNIT := "ca-app-pub-3940256099942544/6300978111" # TEST banner
const REWARDED_AD_UNIT := "ca-app-pub-3940256099942544/5224354917" # TEST rewarded

var _billing = null
var _admob = null

func _ready() -> void:
	if Engine.has_singleton("GodotGooglePlayBilling"):
		_billing = Engine.get_singleton("GodotGooglePlayBilling")
		_billing.startConnection()
	if Engine.has_singleton("AdMob"):
		_admob = Engine.get_singleton("AdMob")
		_admob.initialize()

func billing_connected() -> bool:
	return _billing != null

func ads_connected() -> bool:
	return _admob != null

func buy(product_id: String) -> void:
	if _billing == null:
		purchase_finished.emit(product_id, false,
			"Store is not connected yet. This purchase will work after the game is published on Google Play.")
		return
	# GodotGooglePlayBilling plugin API.
	_billing.purchase(product_id)

func show_banner() -> void:
	if _admob != null:
		_admob.load_banner(BANNER_AD_UNIT, 2) # 2 = bottom

func hide_banner() -> void:
	if _admob != null:
		_admob.hide_banner()

func show_rewarded_ad() -> void:
	if _admob == null:
		rewarded_ad_finished.emit(false,
			"Ads are not connected yet. They will work after AdMob is set up.")
		return
	_admob.load_rewarded(REWARDED_AD_UNIT)
	_admob.show_rewarded()

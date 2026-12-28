# Android plugins to add before real money goes live

The game code already calls these plugins safely. If a plugin is missing,
the shop/ads simply say "not connected yet" — nothing crashes and no fake
payment happens.

## 1. Google Play Billing (paid upgrades)
- Plugin: GodotGooglePlayBilling (official Godot Android plugin)
  https://github.com/godotengine/godot-google-play-billing
- Download the release AAR, put it in `addons/GodotGooglePlayBilling/`,
  enable it in Project Settings > Plugins / Android export.
- In Play Console create the exact product IDs from `scripts/monetization.gd`:
  gems_100, gems_550, gems_1400, vip_no_ads, all_characters, starter_pack.
- Billing only returns real prices/payments after the app + products are
  published (at least to a closed test track) in Miryam's Play Console.

## 2. AdMob (banner + rewarded ad)
- Plugin: Godot AdMob Android plugin (e.g. poingstudios/godot-admob-plugin)
  https://github.com/poingstudios/godot-admob-plugin
- Create an AdMob account + app in Miryam's name, create one banner unit and
  one rewarded unit.
- Replace the Google TEST ids in `scripts/monetization.gd`
  (ADMOB_APP_ID, BANNER_AD_UNIT, REWARDED_AD_UNIT) with her real ids,
  and add the AdMob app id to the Android manifest as the plugin docs say.
- Ads pay only after the app is live with real players.

# Temple Treasure Run — Android game package

Real Godot 4 game (not a browser page) for Google Play, built in the cloud
with GitHub Actions because Miryam has only a phone.

- `project.godot`, `main.tscn`, `scripts/` — game code (English UI)
- `assets/models/` — 10 realistic CC0 characters + lion (see LICENSES.md)
- `assets/textures/` — generated stone/moss/bark/leaves/water textures
- `scripts/monetization.gd` — Play Billing products + AdMob slots
  (ready code, NOT live money until store/AdMob setup — see addons/README.md)
- `.github/workflows/build-aab.yml` — cloud build of a signed AAB
- `store/` — English listing, icon, feature graphic, products, privacy draft
- `מדריך-העלאה-מהטלפון.md` — Hebrew step-by-step phone guide

Status: package prepared locally; AAB not built yet (first build runs in
GitHub Actions); nothing uploaded to Google Play yet.

# Spintop (working title)

A spinning-top battler, a prototype for the phone (portrait). Godot 4.5.

A roguelike run of 12 fights (shops on the way, a boss at the end). Raise your top's TIP, WEIGHT and LAUNCH, fit gear (rifle, laser, missiles, blades, magnet, mines, guard) into its slots. Launch: tap where on the rim, tap the power. Then it moves by itself; you DASH and aim the rifle, laser and missiles when they're ready (time slows while you aim).

Tests: `godot --headless --path . --script res://tests/spot.gd`.
Build: `build_apk.bat`. Release: `python tools/release.py 0.2 "what changed"`.
Dev: `--stage <n>`, `--gear missiles:2,laser`, `--go` (launch at once), `--reward`, `--shop`.
All numbers are placeholders (scripts/data.gd).

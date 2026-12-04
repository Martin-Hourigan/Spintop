# Spintop (working title)

A spinning-top battler, a prototype for the phone (portrait). Godot 4.5.

- **Garage**: pick your RING (how it hits), WEIGHT (mass, stamina) and TIP (grip, drive) from the parts you own. FIGHT.
- **Launch**: a top swings round the rim - tap to set where; a power meter goes up and down - tap to launch (the gold zone spins it more).
- **Clash**: the tops spin about the bowl by themselves. Swipe to nudge yours (3 a round, costs spin). Hits fill a meter - RUSH dashes at the other top, hitting harder.
- **A round ends** when a top flies OUT over the rim (2 points), BREAKs apart (2) or spins out (1). First to 3 takes the match; win and pick a new part; five opponents on the ladder.

Tests: `godot --headless --path . --script res://tests/spot.gd`.
Build: `build_apk.bat`. Release: `python tools/release.py 0.2 "what changed"`.
Dev: `--fight <n>` (straight into a clash with opponent n), `--rung <n>`, `--reward`.
All numbers are placeholders (scripts/data.gd).

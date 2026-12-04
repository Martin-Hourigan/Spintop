# Spintop - plan

Martin (2026-12-04): a spinning-top battler (our own tops - no Beyblade
names, parts or look), a prototype to try on the phone; fixed camera,
nearly isometric; "make assumptions on the rest".

## Built (v0.1, first assumptions - all MY CALLS)
- Fixed orthographic camera at 52 degrees down; a bowl (height 0.03 r^2,
  radius 5) with a red rim, on a wooden table; pixel textures, crisp 3D.
- Tops: ring (Crown, Fang, Saw spiky; Shell smooth; Dome), weight (Middle,
  Light, Heavy, Rim), tip (Ball, Needle, Flat, Rubber); built from simple
  shapes in your colour / the opponent's. They spin (capped so they don't
  strobe), wobble more as they slow, topple, fly out, burst into pieces.
- Motion is our own simulation on the bowl (not the physics engine): the
  slope pulls to the middle, the tip's drive pushes along (Flat / Rubber race
  round), grip and air slow it, spin drains (more when moving fast).
  Collisions: thrown apart (bounce + a kick from spin x attack), spin lost
  (attack / defence), the burst meter worn on hard hits. Over the rim faster
  than 1.8 m/s outward: OUT.
- Launch: aim (a marker swings round the rim, tap) then power (a meter goes
  up and down, tap; 0.84-0.96 is PERFECT: +15 spin).
- Clash control: swipe to nudge (3 a round, -5 spin), RUSH when 4 hits have
  filled the meter (a dash at the other top, double attack for 0.6 s).
- Points: OUT 2, BREAK 2, SPUN OUT 1; first to 3. Rounds past 40 s go to
  the one spinning faster. Both at once: a draw, replayed.
- A ladder of 5 opponents (PIP, BRAM, VEX, OKKO, RAZ), each with parts,
  launch power and how often it nudges at you. Win: pick one of three new
  parts (it goes on). Lose: back to the garage to try again.

## Open
- How much control in the clash (none / a little / a lot) - built "a little".
- Sounds, a better launch (a ripcord drag?), arenas, the roguelike map.

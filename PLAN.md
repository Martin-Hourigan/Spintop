# Spintop - plan

Our own spinning tops (no Beyblade names, parts or look). A phone roguelike
with a fixed, nearly isometric camera.

## Direction (Martin, 2026-12-05)
- Option 1: you build the top and launch it, then watch. The skill is in the
  build and the launch; the clash plays out by itself.
- Three stats to raise: TIP (how cleanly it spins), WEIGHT, LAUNCH (how hard
  it's spun). Small roguelike upgrades.
- Gear on the top: one slot to start, more unlocked / bought in a shop.
  Homing missiles, a laser, and more.
- Little enemy tops too: e.g. fight 5 little ones.
- Picking anything shows what it changes.

## Martin, 2026-12-05 (later)
- A little strategy: you still don't steer, but a DASH, and you aim the
  weapons. Laser = a beam shot out (not sweeping). Missiles fly up and down
  with an area explosion. A rifle (plain shots).
- Agreed: aimed gear waits for you to aim it; your own missile blast hurts
  you too; time goes slow (not paused) while you pick.

## Martin, 2026-12-05 (arena)
- Keep the bowl round, 25% bigger. The camera zooms in to keep the tops in
  view - the closer they are, the closer in, only so far.
- Charge times about twice as long. DASH weaker by default and it has to
  charge up. RIFLE: 1 shot by default.

## Built (after v0.5, not released) - MY CALLS
- Bowl radius 5 -> 6.25. Camera: whole bowl (view 24) before a fight; in a
  fight it eases to fit the tops still spinning with 2.4 room round, no
  closer than view 13, centring on them the closer in it is.
- Charge times doubled: rifle 4.4/3.6/2.8 s, laser 10/8.4/6.8, missiles
  8.4/7.2/6.0 (theirs still 35% slower).
- DASH levels 1-3 (rewards and the shop): speed 3.8/5.0/6.2, ready in
  8/7/6 s, starts each fight empty.
- RIFLE shots by level 1/2/3, 4 each.

## Martin, 2026-12-05 (physics)
- Stopped / knocked-out tops must really interact with the playfield, not
  animate and clip through the floor.

## Built (after v0.6, not released)
- A top that stops or is knocked out becomes a real physics body (Jolt):
  a squat cylinder on a small tip, mass from its weight. It falls over onto
  the bowl and slides down it; knocked out, it's thrown up and out over the
  rim (2.6-4 m/s out, 4.5 up) and bounces on the table. Bowl, rim, outer
  wall and table are solid. Spinning tops carry an invisible block that
  shoves fallen ones aside (spinning tops still move by their own rules).

## Martin, 2026-12-05 (v0.8)
- Zoom back out when the fight's done (not in on yours), to see how it looks.
- Tops lose spin about half as fast: you should lose by hits or knockout
  rather than just stopping.
- Change colours and patterns on the top; an icon in the middle.

## Martin, 2026-12-05 (the launch)
- The launch should be the exciting part: the top dropped in, not already
  spinning in the bowl. No launcher / rip cord device - it just drops in.

## Built (after v0.8, not released) - MY CALLS
- AIM and POWER: every top hovers 4 up over where it'll land, a shadow on
  the bowl straight under it (the sun's shadow off while it's up). Yours
  spins faster as the power meter rises.
- The launch tap: they drop in (yours first, theirs up to 0.18 s after),
  land with sparks and a ring of dust (a shake for yours), then race off at
  their launch speed. The fight's clock and win/lose start once all are down.

## Martin, 2026-12-05 (shape)
- Sliders for shape and size, which change weight, damage and spin; more
  material costs something or is capped. Agreed: a material CAP (reshaping
  is free within it), shape replaces the WEIGHT stat, a WORKSHOP with SHAPE
  and PAINT tabs, enemies keep fixed builds for now.

## Built (after v0.10, not released) - MY CALLS
- WORKSHOP (by FIGHT): SHAPE tab sliders - SIZE 80-130%, BLADES 2-8, LENGTH,
  SHAPE round..hook..fang (blends between), THICKNESS, WEIGHT AT
  centre..rim. A MATERIAL bar (used / cap); a slider stops where the cap
  does. Bars for ATTACK, DEFENCE, WEIGHT, SPIN TIME, against how they were
  when you came in (green more, red less).
- Material = 10 x size^2 x (0.7 + 0.6 thick) x (0.75 + blades x length / 8):
  the starting shape is 10; cap 12 at MATERIAL 1, +3 a level (the stat that
  replaced WEIGHT; rewards and the shop raise it).
- Mass 0.55 + 0.045 x material. Attack from blades, length, shape (fang
  x1.25, round x0.8). Round blocks 25% of spin lost to hits (hook 10%).
  Drag (spin lost) up with blades x length and size; weight at the rim
  -15%, at the centre +15% (but centre is thrown 15% less by hits, rim 15%
  more). Reach from length. Launch spin / sqrt(mass): heavy spins up slower.
- The shape's kept between runs (with the paint); a new run cuts it down to
  fit your material if it's over.

## Martin, 2026-12-05 (steps, not sliders)
- Sliders make no sense: 63% vs 64% and suddenly a whole point more. Each
  thing goes up one step at a time instead.

## Built (after v0.11, not released) - MY CALLS
- SIZE (80-130% in 10s), BLADES (2-8), LENGTH and THICKNESS (0-100% in
  25s): - and + buttons, a pip per step, each step up a material point.
  SHAPE (round / hook / fang) and WEIGHT AT (centre / middle / rim): < >,
  free. MATERIAL in whole points: the starting shape uses 8, cap 10 at
  MATERIAL 1, +1 a level (17 at 8; everything at most is 19). A + with no
  points left does nothing; the material row flashes red.

## Martin, 2026-12-06 (two modes)
- A second mode in this game (not a new game): a survive-the-waves one (not
  named after the game it's like). Movement; a varied arena with dips and
  valleys, angular so you can see what's down; all gear fires by itself on
  timers; stacking upgrades; different starting gear. Do it first.
- No spin lost over time (it just petered out). Multi-top fights: everyone
  evenly spaced. Weight placement off the workshop (fixed for now).
- Later, the ladder simplified: maybe no weapons on the top - little
  passives instead, no aiming pause, it plays by itself.

## Built (after v0.12, not released) - MY CALLS
- Both modes: no spin lost over time (only hits); ladder tops launch evenly
  round the rim.
- SWARM (menu button): an arena 36 x 36 of flat triangles (2 m squares),
  14 random hills and dips, rising to red walls, flat in the middle, coloured
  by height in bands (deep blue, green-grey, sand), 4 pits (fall in: gone;
  you: -35% of your most spin, dropped back in the middle). Hills pull at
  0.4 x gravity. The camera follows you.
- Drag anywhere to steer (a stick, 26 px for full: 7 m/s a second); you
  start with 80 spin = your health, no loss over time; +1 back a knockout.
- Pick your first gear: rifle, laser, missiles or blades. All gear fires by
  itself at the nearest (charging at 0.45 x the ladder's times); your
  missiles don't hurt you here; lasers go 9 m. Up to 4 gear.
- Waves drop in 9-12 m from you: minis from the start (every 1.3 s, more at
  once as time goes), brutes from 0:50, gunners (rifle) 1:40, bombers
  (missiles) 2:40; at most 36. RAZ the boss at 5:00: beat it to win.
- Experience: mini 1, brute 4, gunner 5, bomber 6; level 2 at 4, +3 a level.
  Level up: 3 of - new gear, gear up a level (to 3), boosts that stack to 5:
  POWER +15% hits, HEAVY +15% weight, SPEED +12% steer, MAX SPIN +15,
  QUICK -10% charge, LEECH +1 spin a knockout.

## Martin, 2026-12-06 (ladder plays itself)
- The ladder runs itself: the AI aims and dashes; no buttons or bars.
- Start: a choice of 3 weapons, then mostly level that weapon up; another
  weapon only offered now and then.
- Next (to agree): combinations when you own two weapons (offered in the
  upgrades), and maybe a 4th weapon.

## Built (after v0.13, not released) - MY CALLS
- Ladder fights: no buttons; your top fires by itself at the nearest and
  dashes by itself - out of an enemy missile's blast or a laser's line, or
  now and then at a top 1.6-5 m away to ram it.
- PLAY: pick your weapon - rifle, missiles or laser. Weapons have 5 levels
  now (the rest of the gear 3). A reward's first card is your weapon up a
  level; another weapon turns up in 15% of rewards (30% in a shop), as long
  as you've a free slot (a slot can now be a reward too).

## Martin, 2026-12-06 (four weapons, combos)
- Rifle split into HOMING and RAPID. Laser is a rail shot (through all in
  its line). Combos when you own two: homing + laser bounces once at its
  first level; rapid + missiles and rapid + laser: less damage, faster.
  Missiles: a tube facing up in the middle of the top; rapid missiles three
  tubes; each weapon its own look. Missiles + laser: a lobbed missile that
  shoots lasers down at tops as it flies over. "Go with that and push."

## Martin, 2026-12-06 (swarm)
- No black pits in SWARM. Your top doesn't lose spin from contact with (at
  least) the smaller tops.

## Built (after v0.14, not released)
- SWARM: no pits (the code's kept: terrain.build(seed, pit_count)). Minis
  are harmless: bumping into you takes none of your spin (they still knock
  you about, and lose theirs). Brutes, gunners, bombers and the boss still
  hurt on contact.

## Martin, 2026-12-07 (THE PIT)
- Not into the swarm mode; the active game may not be very good. He liked
  a horse-betting game: gambling, judging things just by how they look,
  sometimes it goes horribly wrong. So: a betting mode, the main mode.
- Generated tops with names; odds go up/down with wins and losses (the ones
  you watch and simulated ones). No rumours. Duels and free-for-alls (more
  payout). You only watch; the launch strength is somewhat random. Goal $1
  million; start with $100; a kid's allowance of $20 a day (broke: wait
  for tomorrow). Builds random within a cap with variation (blade count in
  whole steps, size etc. any amount). Later maybe: smash tops into parts
  and put them together in a machine (not now). Ladder and swarm off.

## Martin, 2026-12-07 (hub, leagues, owners)
- A part on top in the middle that doesn't spin: the weapons come out of
  it, the decal's on it (patterns on the ring still spin).
- Leagues: start betting on plain tops (wood, metal, something else) with
  no weapons, then a powered league (then maybe a robot league - later).
  Getting into them: own a top that wins matches / a tournament - later.
- Owners spin the tops in: judge them too (looks strong, looks determined).
  Later: training your own spin. "Make some assumptions. Build it, push it."

## Martin, 2026-12-07 (a proper simulator)
- The hub always tracks the one it's aiming at; in a free-for-all maybe a
  personality picks (nearest, weakest, strongest...).
- Shots out of the end of the gun; missiles out of launch tubes - mortars
  either side of the hub; the gun out the front. A rocket burst on a dash.
- Bet caps: $20 to start, then $50, $100 as you win. The powered league
  needs a $300 deposit.
- Plain tops circled forever without meeting: always pull them in enough
  to collide; tips back (how fast it moves). Speed: normal x2, fast x4.
- A town: your house (sleep: end the day), the leagues - WOOD and METAL
  (separate; spin lost over time again) and POWERED (weapons cost spin: fire
  or keep spinning). Weapons push back; shots and missiles weigh something
  (lighter as you fire; side tubes push it off balance). A FIRE button:
  pick when it attacks / hold for the machine gun. "Make this a proper
  simulator, and then push."

## Martin, 2026-12-07 (spin direction)
- No spin (health) bars over the tops - not even ours, when we make them.
- Clockwise or counterclockwise, per top / owner (a recurring player's
  preference); opposite spins smack into each other right away.

## Martin, 2026-12-07 (blades)
- Simulate the tops hitting their spikes into each other, not just circles.

## Built (after v0.21, not released) - MY CALLS
- Two tops touch where their blade outlines meet along the line between
  them, as the blades are turned right now (a tip that way reaches out; a
  gap lets them closer) - so they catch and chatter as the blades go round.
  The blades' turning is part of the simulation (what you see is where
  they are). Each hit's strength x (0.6 + 1.2 x how steep the outline is
  there): a blade's edge head-on hits hard, a round lobe glances off.
- (Replaced by the shape-against-shape version below.)

## Martin: "option 2 for now; full simulation later as a test if wanted"
- Built: SHAPE AGAINST SHAPE at blade height. Each top's outline (looked
  up at 128 angles) turned as it is now; each one's outline points facing
  the other (+-70 deg, every ~6 deg) tested inside the other's outline; the
  deepest point in is the contact - its push is along the other outline's
  real normal there (so they snag and glance off at angles, not just along
  the line between them). Height: each top's blade band (the ground, the
  ring's height, its lean that way, half its thickness); bands that miss
  pass over / under - only the bodies underneath (r 0.42) can meet. Spin:
  each top is carried along the way the other's blades move at the contact
  (x 0.35 of the hit x that top's spin). Edge steepness as before.
- Option 1 (Godot's own 3D physics for the spinning tops) not tried: kept
  as a test to swap in if wanted.

## Martin, 2026-12-07 (true sim, look)
- Build the full simulation as a different mode (TRUE SIM); the current
  one stays as it is. The update button: just UPDATE. A general sweep of
  the UI - it's all very basic; make it snazzier.

## Built (after v0.22, not released) - MY CALLS
- TRUE SIM (menu): THE PIT with every top a real 3D Jolt body - a solid
  piece per blade (its outline, convex), the hub, the weight disc, the tip
  (sharp: a small ball; ball; flat: a pad); mass with its ammo; centre of
  mass low. Dropped in from above, spun for real (up to 50 radians a
  second - slow enough a physics step for blades to hit), bouncing (0.45),
  tip friction (sharp 0.12, ball 0.3, flat 0.7), spin slowing (angular
  damping by tip). The one fake: the engine doesn't do a spinning top's
  way of staying up, so a force holds it upright (60) and steadies it (6),
  both by how much spin it has - slow, it wobbles and falls. The same pull
  to the middle. Weapons still work: what they do is put into the bodies.
  Out over the rim / fallen over / out of spin: out. Physics at 180 steps a
  second (x the speed: each step stays small). Sparks where they clash.
- UPDATE (not CHECK FOR UPDATES); UP TO DATE.
- The look: rounded panels with a shadow and a light top edge; raised
  buttons (a darker lip, a shine); rounded bars; titles with an outline and
  a shadow. Menu: the name over a fading band with a gold rule, the buttons
  on a dark card, TRUE SIM blue with 'REAL 3D PHYSICS' under it, a pill
  UPDATE, the version bottom right. THE PIT: a dark top bar with a gold
  line, your money in a pill; the town with lit windows, door knobs, roof
  highlights, shadows, trees, status pills, a framed info panel; rounded
  rows with the odds as badges, the picked one ringed in gold; the result
  in a gold-framed banner.

## Built (v0.19) - MY CALLS
- THE PIT shows only names over the tops (no spin bars).
- Every owner always spins one way (half clockwise, half counter). The top
  turns that way and is launched round the rim that way: opposite spins
  come at each other head-on, the same chase each other round. Opposite
  spins clashing hit each other 25% harder. The owner card says which way.

## Built (v0.18) - MY CALLS
- HUB: turns to its target every moment. HABITS (each powered top): goes
  for the nearest, the weakest, the strongest, or one it won't let go of.
- Weapon parts on the hub: mortar tubes either side leaning out (barrage a
  third at the back), the gun's barrels out the front, the laser's lens
  front-left (pulse three across), the homing dish at the back. Shots start
  at those points (the hub turned to its target).
- Ammo (powered): rapid 60 (0.004 each), homing 14, missiles 3 (0.08),
  barrage 9, hunters / sky laser 3, mines 5, seekers 80 - lasers need none.
  The top weighs more with it; lighter as it fires. Every shot pushes the
  shooter back (missile 0.7, rapid 0.12...) and costs it spin (laser 3,
  missile 2, rapid 0.25...); a missile out of a side tube shoves it sideways.
- DASH: fire and smoke out the back.
- Tips: SHARP (slow, grips, lasts), BALL, FLAT (races, hits x1.15, drains
  fastest). Spin lost over time in every PIT league. The bowl pulls tops to
  the middle at 0.5 m/s a second, +0.15 a second as the fight goes on.
- Fights at x2 (>> : x4).
- TOWN: HOME (sleep: overnight fights, +$20), WOOD LEAGUE, METAL LEAGUE (4
  duels each; stone's gone), POWERED (in for $300 once; 3 duels + a
  free-for-all). Each league once a day, then DONE TODAY till you sleep.
- Bet limits: $20; 3 bets won $50; 8 $100; 15 $250; 25 $1,000; 40 $5,000;
  60 $25,000; 90 no limit.
- FIRE: back a powered top with a weapon and it holds fire; hold the big
  FIRE button and it fires whenever a weapon's ready (shots left shown).
- Saves from v0.17 start over.

## Built (v0.17) - MY CALLS
- Every top has a HUB: a raised dark disc with the white dome and decal;
  it tilts with the top but doesn't spin; weapons are on it and it turns
  to face what it fires at. Blades and guard stay on the spinning ring.
- Two leagues, both open; pick one each morning. BASIC: 24 tops of WOOD
  (light: weight x0.8), STONE (x1.15, shrugs off 18% of hits, hits x0.9)
  or METAL (x1.3, hits x1.15) - wood grain, speckled stone, shiny metal; no
  gear, no dashes; 4 duels a day. POWERED: as before (3 duels + a
  free-for-all). Each league its own roster; both have fights overnight.
- OWNERS: a name (BIG SAL, QUICK IKE...), strength and nerve (hidden). They
  set the launch: middle 0.45 + 0.4 x strength; spread 0.06 + 0.3 x (1 -
  nerve). Shown as a portrait when you look at a top: shoulders and arms
  by strength; brows sloping in, a firm mouth and (very steady) a red
  headband by nerve, or a wobbly mouth and (very nervous) sweat.
- Saves from v0.16 start over (the leagues are new).

## Built (v0.16) - MY CALLS
- THE PIT (PLAY on the menu; ladder and swarm hidden, code kept). A roster
  of 24 tops (names: two words, e.g. PALE ANVIL), each: size / blades /
  blade length / thickness sharing a budget of 1.4-2.6 (of 4), a blade
  shape anywhere round..fang, random paint, 55% a weapon (level 1-3), 10%
  a combo, 20% a bit of gear, a launch range (how hard it tends to be
  launched), a hidden spark. 120 made-up fights before day 1 give records.
- A day: 3 duels, then a free-for-all of 4-6. Before each: the tops in the
  bowl with names; a row each (W/L, odds); tap one: a close look, and it's
  the one you back. Stake -10 -1 +1 +10 ALL; BET or JUST WATCH. They drop
  in (each launched within its range) and fight: every top for itself,
  all gear and dashes by themselves; last spinning wins (past 45 s: the
  one spinning fastest; none left: a draw, stakes back). >> watches at x3.
- Odds: Elo ratings (start 1000, K 40, split over a free-for-all's losers)
  -> chances -> 1 / chance less a 10% cut (at least x1.05). Between days 14
  fights nobody watched (the stronger usually wins - weight, hits, guard,
  weapon, spark, launch).
- $100 to start, +$20 every morning, goal $1,000,000. Saved
  (user://pit.json) after every bet and result.

## Built (v0.14) - MY CALLS
- Weapons: RAPID (a fast stream: 1.6 s down to 0.8, 3-4.5 a shot, 1-3 a
  burst), HOMING (slower shots that turn after their target, 7-12),
  MISSILES, LASER. Five levels each. A run offers 3 of the 4 to start.
- COMBOS (both weapons at level 2+; it takes both their places - a slot
  back; 3 levels; offered as the second reward card / in level ups):
  SEEKERS (rapid + homing: a stream that curves in), BARRAGE (rapid +
  missiles: three tubes, three smaller missiles, faster), PULSE LASER
  (rapid + laser: weaker beams, faster), HUNTERS (homing + missiles:
  missiles that chase their target), CHAIN LASER (homing + laser: bounces
  on to the next top within 5 m - 1, 2, 3 times), SKY LASER (missiles +
  laser: lobbed, zapping tops within 1.8 m below it as it flies, then a
  blast).
- Looks: missile tube in the middle (barrage three, sky laser a lens on
  top), rapid a three-barrelled gun front right, homing a dish back right,
  laser a lens back left (pulse three small ones, chain a pink coil).
- Both modes. GUNNER now has RAPID.

## Built (v0.8) - MY CALLS
- Camera: back to the whole bowl as soon as a fight ends.
- Spin lost over time halved: TIP 2.1/s at level 1 (down 14% a level),
  every foe's halved, 0.25/s for each m/s moved. Hits unchanged.
- PAINT (button by FIGHT): main colour and second colour (10 each), pattern
  (classic, solid, two-tone, stripes, band, dots), icon on the middle (none,
  star, heart, bolt, skull, eye, crown, moon, ring). Kept between runs
  (user://spintop.cfg). Gear on the top moved off the middle so the icon
  shows.

## Built (v0.5) - details are MY CALLS
- Clash buttons along the bottom: DASH (every 4 s, -4 spin) + your aimed
  gear. Tap one when it's ready (gold), then press-drag-let go in the bowl
  to aim; time runs at 15% while aiming. Tap it again to not.
- RIFLE (you start with it): a burst of 3 bullets in a line, 3/4/5 each,
  ready every 2.2/1.8/1.4 s.
- LASER: an instant beam to the rim, hits everything along it 14/18/22,
  every 5/4.2/3.4 s.
- MISSILES: lobbed onto a spot (0.8 s in the air, a circle shows where),
  blast 1.3/1.5/1.7 wide, 10/13/16 to everything in it, yours too.
- Theirs fire by themselves at you, charging 35% slower: lasers show a
  flashing line for 0.6 s first, their missiles take 1.2 s and show a red
  circle - dash out of the way.
- New foe BOMBER (missiles); GUNNER has a rifle now. Rewards can offer a
  slot.

## Built (v0.3)
- Menu (two tops battling behind it, PLAY / CONTINUE / NEW RUN, check for
  updates), pause in a fight (RESUME / RESTART / MAIN MENU).
- A run of 12: fights, 3 shops, a boss (RAZ: missiles 2, laser, guard).
  Swarms of MINIs (3, 5, and 4 with a GUNNER).
- 3 hearts; a fight lost costs one and you go again; none left: run over.
- Stats 1-8: TIP = spin lost a second (4.2 down by 14% a level), WEIGHT =
  mass (0.85 +0.15), LAUNCH = most spin (70 +10).
- Gear, levels 1-3: MISSILES (homing, every 2.6/2.0/1.5 s), LASER (a beam
  sweeping round, burns spin), BLADES (reach, harder hits), MAGNET (pulls the
  nearest in), MINES (dropped behind, arm, go off), GUARD (blocks 30-60% of
  spin lost to hits). Enemy tops carry gear too.
- Slots: 1 to start, up to 3 (shop, 15 gold).
- Win: gold (6 + 2 a top) and a pick of 3 (stat +1, new gear if a slot's
  free, or gear up a level). Shop: 3 gear, 1 stat, a slot, a heart.
- No nudges / RUSH any more (option 1).
- Launch: tap where on the rim, tap the power (gold zone = more spin).

## Open
- Tilt the phone to tilt the arena (offered, not built).
- Sounds; more gear and enemies; a map with choices; arenas.

## SPIN CITY (v0.26, a new menu mode; everything else left as it was)
Martin (2026-12-08): build a horsey-game-style betting mode as if fresh -
"a little area you move around", duels and free-for-alls, full assumptions.
All MY CALLS (scripts/spincity.gd, spin_roster.gd, spin_sim.gd; tests/spincity.gd):
- 2D, seen from above. A neon betting hall: tap to walk the kid about -
  BOOKIE (bet on the next fight or just watch), FORM board (everyone's record,
  last five), THE PIT (watch the next one), HOME (sleep: a new day, $10
  pocket money; the rest of today's fights go on without you). Two regulars
  wander about; tap one for a daft line.
- 16 generated tops with silly names, googly-eyed caps, colours/patterns,
  size, spikes, weight, stamina, hits, grip, a personality (brute charges,
  coward runs, lazy drifts, show-off dashes, wobbler wobbles, steady circles;
  eyes give it away 70% of the time), a mood each day.
- 5 fights a day: duel, duel, free-for-all (4-6), duel, free-for-all.
  Odds from form (record + last five), 12% bookie's cut; stakes -5/-1/+1/+5/ALL.
- Fights: sloped round pit, clashes (spikes, weight, opposite spins grind),
  ring-outs into the crowd, topples, pigeon / sneeze / coin mishaps,
  commentary box, x3 speed. Last one spinning wins (45 s: longest spin).
- $100 start, goal $1,000 for a top of your own (just a message so far).
  Testing mode: $100,000, own save.

### SPIN CITY v0.27: the town
Martin (2026-12-08):
- No walking inside the arena: tap and go to the thing. Walking is for the streets (arena, store, house).
- Store upgrades: a bicycle, then a faster one ("a 10 speed"), a street map.
- Find tops: build them, fish parts out of the trash, the plants. "Make assumptions and push."
All MY CALLS (scripts/spin_town.gd; spincity.gd):
- **Town:** a 20x34-tile street grid (16 px tiles) that scrolls with you. It's dark until you've been near, and the STREET MAP shows it all.
  - Places: SPIN CITY (the arena), TOY STORE, HOME, SCRAPYARD, a park with trees.
  - Six bins on the streets.
  - Tap a place: walk to its door along the streets, then go in.
- **Arena:** BOOKIE / FORM / THE PIT / EXIT are instant taps.
- **TOY STORE:**
  - BICYCLE $40 (on foot 34 px/s, bike 75).
  - TEN-SPEED $150, needs the bike (125).
  - STREET MAP $25 (reveals the town; a MAP button, tap a place to go).
  - A SHOP TOP $1,000 (strong).
- **Searching:** bins (55%), park trees (60%) and the SCRAPYARD (75%). Each can be searched once a day; a glint shows the ones not searched yet.
  - Parts are a BODY (size, weight, colour), a TIP (stamina, grip) or a RING (spikes, hits), with quality 0.9-1.1.
  - Bins have household junk, trees acorns / conkers / thorns, the scrapyard metal (cog, hubcap, bearing, saw blade).
- **HOME:**
  - WORKBENCH: pick a body + tip (+ ring) and build. You hold one top; a new one replaces it. Personality is random.
  - SLEEP.
- **Your top:** the BOOKIE offers ENTER YOUR TOP ($10). It takes the last top's place in that fight. A win pays a purse: $40 for a duel, $80 for a free-for-all. You can bet on it too, and it has its own record and form.

### SPIN CITY v0.28: ways out, clearer
Martin (2026-12-08):
- Defeated tops should be clearer; going over the edge and flying up was confusing.
- Wanted a moat between the pit and a cage, with the crowd behind.
- Knocked out = falls whole; beaten by damage = breaks into its component parts.
Done (MY CALLS on the details):
- **Arena layout:** pit (R 82) → moat (14 px, dark) → cage (posts + mesh) → crowd.
- **Over the edge** fast: drops whole into the moat and lies there, shrunk and darkened.
- **Damage:** tops now have HP separate from spin (45 + 35 x weight). Clashes take HP, and spin at 0.6x the old amount.
  - At 0 HP it SHATTERS: 4 body shards, the cap (crossed eyes), the tip, up to 6 spikes. Pieces skid; over the edge they drop into the moat.
- **Ran out of spin:** topples with crossed eyes, greyed out.
- **Name tags:** only on tops still in.
- **Bug fix:** a top with exactly 1 spike now draws its spike (it was an invalid 2-point shape).
- **Screenshot flags:** --watch-ffa [--shatter].

### THE PIT: ROBOTS (step 1 of 3, built, not released)
Martin (2026-12-22/23):
- "I want to add in the 3d one some metabot style robot torsos so they can hold the weapons etc" (an original robot look, not a copy).
- All the POWERED tops get them; WOOD and METAL stay simple. "it changes the battles to a mech battle but the movements are almost predetermined due to the arena pulling them into the centre".
- "the arms should be able to hold swords and other melee equipment" - then: "An axe, a fist and a spear for the melee weapons."
- Frames come later: "some frames having 4 arm slots and some having more shoulder spots or 2 heads etc"; slots AND "an allotment of equipment points or capacity"; heads have "different kinds of effects and some attacks sometimes"; "empty arms can still do a punch but it's weak"; ignore height; the 2-head frame has no shoulders; one frame with no arms and 3 back slots.
- Back slots (later): "back mounted rockets, extra power banks, movement boosters, extra ammo banks".
- "the only thing that should home is rockets/missiles"; any slot can hold "a specialised tool or passive" instead of a weapon - e.g. an ammo pack that "turns normal ballistics into rocket powered homing shots", or "one that pierces defences".
- No combos with the new system.
- Order: "focus on adding the base weapons, then frames, then specialised equipment". "a standardised size spinner but the blades can be different still".
- "For enemies we just fill each slot."
- Missiles: arm "small rockets that are unguided"; shoulder "bigger but you have less ammo and they home slightly and a bit bigger aoe"; back "just 1 missile per slot and it's bigger explosion and damage and no homing, but it tried to anticipate the shot".
Done - step 1, base weapons (MY CALLS on the details and every number):
- **One robot for now:** a head (looks only), two arms, two shoulders, a back. On the hub: it tilts with the top and turns to its target. Chest in the top's colour, its icon on the chest plate, the second colour on the forearms; head a box (antenna), dome or wedge, from its seed. Built x1.35.
- **Every slot filled** (levels 1-3): arms RAPID / LASER / ROCKETS / AXE / FIST / SPEAR; shoulders MISSILES; back BACK MISSILE. An empty arm punches (weak) - no roster robot has one yet.
- **Spinner:** all POWERED tops size 1.05; the build budget (x0.75) goes to blades, length, thickness.
- **Gone from POWERED:** HOMING, combos, guard / blades / magnet / mines, dashes.
- **Numbers (data.gd ROBOT_PARTS):** RAPID 40 shots; ROCKETS 8 (fly straight to where the target's going, blow up there or on contact, blast 0.7-0.9); MISSILES 2 a shoulder (turn after their target at 1.5 m/s, blast 1.6-2.0); BACK MISSILE 1 (blast 2.2-2.6, 22-30, aims where the target will be when it lands); AXE slow, big knock (reach 0.45 m past the blades); FIST quick (0.3); SPEAR (0.9); PUNCH 1.5 (0.25). Torso 0.12 + each part's weight; ammo weighs as before.
- **Melee arms swing by themselves** whenever something's in reach - FIRE (backing a robot) holds only the guns and missiles.
- **Animation:** guns kick up and back; the axe is held up and chops down; fists, punches and spears jab out. The back missile disappears once fired.
- **TRUE SIM:** the same (it runs the same weapons).
- **Saves:** a POWERED roster from before the robots is replaced (records start over); WOOD and METAL kept.
- Screenshot runs (--shot) don't load or save THE PIT. Dev flags: --powered --look N --watch.
- Fight lengths (12 runs): POWERED duels now 4.3-5.4 s (v0.28: 5.5-12.2 s).

### SPIN CITY: ROBOTS (built, not released)
Martin (2026-12-24): "Can you adapt this stuff to the top down flat version too?" then "Just go with assumptions".
All MY CALLS (scripts/spin_sim.gd, spin_roster.gd, spincity.gd; tests/spincity.gd "robots"):
- All 16 regulars are robots, every slot filled at random (THE PIT's slots, parts and numbers; sizes scaled from metres to the pit's px).
- Your WORKBENCH top and the shop top are robots too, slots filled at random (picking comes with frames / specialised equipment).
- Every top the same size (11.5 px, the middle of the old range); spikes still differ. The body part's size no longer counts, its weight does.
- Seen from above: pack + standing big missile behind, chest (top's colour), shoulder pods (orange dots = missiles left), arms holding the weapon, the cap is the head and keeps the eyes.
- Personalities still move them; the robot turns to the nearest and fires at it; melee swings at anything in reach.
- Weapon hits take HP (shatter at 0); blasts and hits shove. Shattered: its weapons fly off as pieces.
- Overnight fights: +0.1 power per part level.
- Commentary: axe chops, big missile launches, missile hits, lasered.
- Saves from before the robots start a new game. Screenshot runs (--shot) never load or save.
- Seen: fights now end in about 2-13 s, before tops run out of spin, so toppling over rarely happens.

## ROBOT PIT (v0.30; SCRAPPED in v0.31 for MECH ARENA, its menu button and files removed)
Martin (2026-12-27): "implementing these features slowly has lead to a strange unbalanced development, make a new mode that's 3d with all the robot parts, remove the wood and metal leagues, have an electric powered and nuclear powered league. And have the visuals more pixel gritty textures with crisp polygons like a PS1 game". "Go with assumptions, and make it a mode in the current project".
All MY CALLS (scripts/robopit.gd extends pit.gd; data.gd FRAMES / ROBO_*; tests/robopit.gd):
- Plays like THE PIT: town, HOME, betting, FIRE, the normal sim (not TRUE SIM). Own save (robopit.json).
- Leagues: ELECTRIC (start; parts levels 1-2; free) and NUCLEAR (levels 2-3, frames carry +6 points, spin x1.2, $300 deposit). Reactor glow: blue / green.
- Frames (slots, cap points): STANDARD (2 arms, 2 shoulders, back, head; 15), FOUR-ARM (4 arms, back, head; 15), GUNNER (2 arms, 4 shoulders, head; 17), TWIN-HEAD (2 arms, back, 2 heads, no shoulders; 13), NO-ARMS (3 backs, head; 12).
- Parts cost points (+1 a level past 1). Every slot filled at random; over the cap: levels down, then the dearest swapped for the cheapest that fits.
- Arms: RAPID, LASER, ROCKETS, AXE, FIST, SPEAR, SHIELD (blocks shots and lasers from the front). Shoulders: MISSILES. Back: BACK MISSILE, POWER BANK (more spin), BOOSTER (a burst out of a missile's blast, or at its target), AMMO BANK (more ammo for every weapon).
- Heads: SENSOR (fires sooner, leads more), RADAR (missiles home harder), LASER EYE (a small beam from the head), ARMOUR (takes less).
- Specialised, any slot but a head: HOMING AMMO (RAPID shots become rocket-powered and turn after the target), PIERCING AMMO (shots and lasers go through shields and ignore defences).
- Look: low-poly (8-sided round things), a gritty 32 px texture on everything (scratches, seams, rivets, grime), lit per vertex, nearest filtering, full resolution (no screen filter, no wobble). Steel-plate bowl with rust and oil, hazard-striped rim, concrete floor, fog.
- Seen: fights about 4-14 s.


## MECH ARENA (v0.31, a new menu mode written from scratch; replaces ROBOT PIT)

Martin: "I really wanted you to not reuse the old code ... the fights are still as insanely quick as
they were ... forget about the current code base and make a new mode. Again, scrap this new one with
the electric and nuclear. Keep the ideas, change the values, change how it looks, do a fresh look
again, and then push." ("Assumption" = go with my calls.)

Own files only: scripts/mech/ (mech_data, mech_sim, mech_look, mech_ui, mech_mode), scenes/mech.tscn,
tests/mech.gd. Uses none of game.gd / pit.gd / top.gd / arena.gd / roster.gd. (Only the menu button
and the pixel font are shared.)

Ideas kept: frames with slots + capacity points (STANDARD, FOUR-ARM, GUNNER, TWIN-HEAD, NO-ARMS);
arm weapons RAPID, LASER, ROCKETS, AXE, FIST, SPEAR, SHIELD; empty arm = weak punch; shoulder
MISSILES (home slightly, bigger blast, less ammo); BACK MISSILE (one per slot, big blast, aims ahead);
POWER BANK, BOOSTER, AMMO BANK; heads SENSOR, RADAR, LASER EYE, ARMOUR; specialised HOMING AMMO
(rapid shots home) and PIERCING AMMO (through shields and armour); one standard spinner size, blades
differ; rivals fill each slot; ELECTRIC and NUCLEAR leagues.

MY CALLS (all placeholders):
- The fight: flat round floor, no bowl pulling them together. HP and spin are separate: weapons take
  HP (and a little spin), spin drains slowly and on clashes/walls. HP 0 = BROKEN, spin 0 = TOPPLED,
  120 s = JUDGES on HP left. Robots drive, strafe and keep a range (melee close, guns ~3.4 m).
  Weapons have cooldowns of 1.5-9 s, ammo per fight, beams warn first and can be dodged.
  Fights run about 25-120 s in the tests (were 4-14 s).
- No part levels. Parts have points (capacity) and a shop price. All numbers in mech_data.gd.
- The loop: one robot of your own; GARAGE (tap the frame or a slot to cycle what you own), SHOP
  (parts and frames), FIGHT the next rival; 5 rivals a league; win pays more each rung, a loss pays
  $15; beating ELECTRIC opens NUCLEAR (more spin, better rivals). Start $150, RAPID + FIST.
- Fight is watched, with an X1/X2/X4 speed button. No FIRE button, no betting.
- The look: flat cel-shaded colours (3 bands) with ink outlines, floodlit night arena, painted rings,
  terracotta wall panels; the camera follows the pair.
- The name MECH ARENA is a placeholder.
- ROBOT PIT's leftover shared code (ROBO_LEAGUES / FRAMES in data.gd, the PS1 bits in top.gd and
  arena.gd) is unused now; left in place so THE PIT isn't disturbed.

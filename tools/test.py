"""Run only the tests a change touches.

  python tools/test.py                    what the uncommitted changes touch
  python tools/test.py spincity           one suite, all of it
  python tools/test.py spincity:store,bets   just those sections
  python tools/test.py pit swarm          several suites
  python tools/test.py all                everything

Which files touch which tests is the RULES list below: a mode's own files
run its own suite (or just the sections they're about); shared files run
the live modes' suites. Files no test covers (docs, art, shots) run nothing.
"""
import fnmatch
import os
import subprocess
import sys
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GODOT = os.environ.get("GODOT", r"C:\Users\Martin\Programming\Projects\Games\Godot\Godot_v4.5.1-stable_mono_win64"
    r"\Godot_v4.5.1-stable_mono_win64\Godot_v4.5.1-stable_mono_win64_console.exe")
SUITES = ["spincity", "pit", "robopit", "spot", "swarm"]
LIMIT = {"spincity": 90, "pit": 180, "robopit": 180, "spot": 180, "swarm": 120}  # seconds, then it's killed
# (file pattern, what it touches: "suite" = all of it, "suite:a,b" = those sections)
RULES = [
    ("scripts/spin_town.gd", ["spincity:town,store,search,bench,day"]),
    ("scripts/spin_sim.gd", ["spincity:bets,bench,sim"]),
    ("scripts/spin_roster.gd", ["spincity"]),
    ("scripts/spincity.gd", ["spincity"]),
    ("scenes/spincity.tscn", ["spincity:town"]),
    ("tests/spincity.gd", ["spincity"]),
    ("scripts/pit.gd", ["pit", "robopit"]), ("scripts/pit_hud.gd", ["pit", "robopit"]), ("scripts/roster.gd", ["pit", "robopit"]),
    ("scripts/robopit.gd", ["robopit"]), ("scenes/robopit.tscn", ["robopit"]), ("tests/robopit.gd", ["robopit"]),
    ("scenes/pit.tscn", ["pit"]), ("tests/pit.gd", ["pit"]),
    ("scripts/swarm*.gd", ["swarm"]), ("scenes/swarm.tscn", ["swarm"]), ("tests/swarm.gd", ["swarm"]),
    ("tests/spot.gd", ["spot"]),
    # shared by THE PIT and the hidden ladder / swarm: THE PIT's the live one
    ("scripts/game.gd", ["pit", "robopit"]), ("scripts/top.gd", ["pit", "robopit"]), ("scripts/hud.gd", ["pit"]),
    ("scripts/data.gd", ["pit", "robopit"]), ("scripts/shapes.gd", ["pit"]), ("scripts/arena.gd", ["pit", "robopit"]),
    ("scripts/terrain.gd", ["swarm"]),
    ("tests/suite.gd", ["spincity"]),
]


def changed_files():
    out = subprocess.run(["git", "status", "--porcelain"], cwd=ROOT, capture_output=True, text=True).stdout
    return [line[3:].strip().strip('"').replace("\\", "/") for line in out.splitlines() if line.strip()]


def merge(plan, target):
    suite, _, secs = target.partition(":")
    if suite not in plan:
        plan[suite] = set()
    if plan[suite] is None:
        return
    if not secs:
        plan[suite] = None  # all of it
    else:
        plan[suite].update(secs.split(","))


def plan_from(args):
    plan = {}
    if args == ["all"]:
        return {s: None for s in SUITES}
    if args:
        for a in args:
            merge(plan, a)
        return plan
    for f in changed_files():
        for pattern, targets in RULES:
            if fnmatch.fnmatch(f, pattern):
                for t in targets:
                    merge(plan, t)
    return plan


def main():
    plan = plan_from(sys.argv[1:])
    if not plan:
        print("nothing to test (no changed file has tests)")
        return 0
    failed = []
    for suite, secs in plan.items():
        cmd = [GODOT, "--headless", "--path", ROOT, "--script", f"res://tests/{suite}.gd"]
        if secs:
            cmd += ["--", ",".join(sorted(secs))]
        label = suite + (":" + ",".join(sorted(secs)) if secs else "")
        start = time.time()
        try:
            proc = subprocess.run(cmd, cwd=ROOT, capture_output=True, text=True, timeout=LIMIT.get(suite, 120))
            out = proc.stdout + proc.stderr  # (script errors come out on stderr)
            ok = (f"{suite.upper()} OK" in out or out.rstrip().endswith(" OK")) and "SCRIPT ERROR" not in out
        except subprocess.TimeoutExpired:
            out, ok = "TIMED OUT", False
        for line in out.splitlines():
            if line.startswith("FAIL") or "SCRIPT ERROR" in line or "TIMED OUT" in line or (line.startswith("   at:") and not ok):
                print("  " + line)
        print(f"{'OK  ' if ok else 'FAIL'} {label}  ({time.time() - start:.0f} s)")
        if not ok:
            failed.append(label)
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())

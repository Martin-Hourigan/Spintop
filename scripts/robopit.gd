extends "res://scripts/pit.gd"
## ROBOT PIT: THE PIT with robots only - every top a robot on a standard
## spinner (blades still differ), in one of five frames, every slot filled
## within what its frame can carry: weapons, heads, back gear, specialised
## equipment. Two leagues: ELECTRIC (where you start) and NUCLEAR (bigger,
## stronger; a deposit). Low-poly, gritty pixel textures, crisp polygons.

const ROBO_SAVE := "user://robopit.json"


func _ready() -> void:
	TopScript.ps1 = true
	true_sim = false
	super._ready()


func league_ids() -> Array:
	return Data.ROBO_LEAGUES.keys()


func save_path() -> String:
	return "user://robopit_test.json" if test_mode else ROBO_SAVE


func _exit_tree() -> void:
	TopScript.ps1 = false
	super._exit_tree()

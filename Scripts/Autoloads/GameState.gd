extends Node
## Run-wide game state: wanted heat, style combos, strikes, rank progression,
## run stats and persistent best scores. Other systems talk to each other through
## the signals here so they stay decoupled.

signal heat_changed(heat: float, stars: int)
signal stars_changed(previous_stars: int, new_stars: int)
signal combo_changed(chain_count: int, chain_points: int, time_left_ratio: float)
signal combo_banked(chain_count: int, total_points: int)
signal combo_dropped(chain_count: int, lost_points: int)
signal strikes_changed(strikes: int, max_strikes: int)
signal streak_changed(streak: int)
signal rank_changed(rank_index: int, rank_name: String)
signal banner_requested(text: String, sub_text: String, color: Color)
signal camera_shake_requested(trauma: float)
signal bust_progress_changed(ratio: float)
signal run_ended(reason: String)

const SAVE_PATH := "user://tipsy_taxi_save.cfg"

const STAR_THRESHOLDS: Array[float] = [12.0, 32.0, 54.0, 76.0, 94.0]
const MAX_HEAT := 100.0

## Ranks unlock by fares delivered in a run. Each rank tightens the screws a little.
const RANKS: Array[Dictionary] = [
	{"fares": 0, "name": "Rookie Cabbie"},
	{"fares": 3, "name": "Night Owl"},
	{"fares": 6, "name": "Road Menace"},
	{"fares": 10, "name": "Public Nuisance"},
	{"fares": 15, "name": "Tipsy Legend"},
	{"fares": 21, "name": "Taxi Deity"},
]

@export var max_strikes: int = 3
@export var combo_window_seconds: float = 3.0
@export var max_combo_multiplier: int = 6

# Heat tuning
@export var drunk_heat_threshold: float = 0.55 # impairment ratio above which cops notice
@export var drunk_heat_per_second: float = 5.5 # at 100% impairment
@export var heat_decay_per_second: float = 3.0 # when nobody is chasing
@export var heat_decay_delay_seconds: float = 2.5

var heat: float = 0.0
var stars: int = 0
var strikes: int = 0
var streak: int = 0
var rank_index: int = 0
var run_active: bool = false
var game_over_reason: String = ""

# Style chain
var chain_count: int = 0
var chain_points: int = 0
var _chain_timer: float = 0.0

# Run stats
var stats: Dictionary = {}

# Persistent
var best_score: int = 0
var best_fares: int = 0
var total_runs: int = 0
var new_best_this_run: bool = false

var _heat_decay_cooldown: float = 0.0
var _chase_active: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_load_save()
	reset_run()

func reset_run() -> void:
	heat = 0.0
	stars = 0
	strikes = 0
	streak = 0
	rank_index = 0
	chain_count = 0
	chain_points = 0
	_chain_timer = 0.0
	_heat_decay_cooldown = 0.0
	_chase_active = false
	game_over_reason = ""
	new_best_this_run = false
	stats = {
		"fares": 0,
		"time": 0.0,
		"max_stars": 0,
		"best_combo": 0,
		"smashes": 0,
		"cops_wrecked": 0,
		"escapes": 0,
		"peds_hit": 0,
		"best_air": 0.0,
		"top_speed": 0.0,
	}
	emit_signal("heat_changed", heat, stars)
	emit_signal("strikes_changed", strikes, max_strikes)
	emit_signal("streak_changed", streak)
	emit_signal("rank_changed", rank_index, RANKS[0]["name"])
	emit_signal("combo_changed", 0, 0, 0.0)
	emit_signal("bust_progress_changed", 0.0)

func start_run() -> void:
	reset_run()
	run_active = true

func _process(delta: float) -> void:
	if not run_active:
		return
	stats["time"] += delta

	# Drunk driving is noticed by the police.
	var impairment := GlobalActions.get_impairment_ratio()
	if impairment > drunk_heat_threshold:
		var over := (impairment - drunk_heat_threshold) / maxf(1.0 - drunk_heat_threshold, 0.01)
		add_heat(over * drunk_heat_per_second * delta, false)

	if _heat_decay_cooldown > 0.0:
		_heat_decay_cooldown -= delta
	elif not _chase_active and heat > 0.0:
		_set_heat(heat - heat_decay_per_second * delta)

	if chain_count > 0:
		_chain_timer -= delta
		emit_signal("combo_changed", chain_count, chain_points, clampf(_chain_timer / combo_window_seconds, 0.0, 1.0))
		if _chain_timer <= 0.0:
			bank_combo()

# ---------------------------------------------------------------- Heat

func add_heat(amount: float, resets_decay: bool = true) -> void:
	if not run_active:
		return
	if resets_decay:
		_heat_decay_cooldown = heat_decay_delay_seconds
	_set_heat(heat + amount)

func set_chase_active(active: bool) -> void:
	_chase_active = active

func drop_heat_to_star(star_level: int) -> void:
	var target := 0.0
	if star_level > 0:
		target = STAR_THRESHOLDS[clampi(star_level, 1, STAR_THRESHOLDS.size()) - 1]
	_set_heat(minf(heat, maxf(target - 0.01, 0.0)))

func _set_heat(value: float) -> void:
	heat = clampf(value, 0.0, MAX_HEAT)
	var new_stars := 0
	for threshold in STAR_THRESHOLDS:
		if heat >= threshold:
			new_stars += 1
	if new_stars != stars:
		var prev := stars
		stars = new_stars
		stats["max_stars"] = maxi(stats["max_stars"], stars)
		emit_signal("stars_changed", prev, stars)
	emit_signal("heat_changed", heat, stars)

func get_heat_score_multiplier() -> float:
	return 1.0 + 0.25 * float(stars)

# ---------------------------------------------------------------- Style chain

## Adds stunt points to the current style chain. Points bank (multiplied by the
## chain length) once no new stunt lands within the combo window.
func add_style(points: int, label: String, world_position: Vector3 = Vector3.ZERO) -> void:
	if not run_active or points <= 0:
		return
	chain_count += 1
	chain_points += points
	_chain_timer = combo_window_seconds
	stats["best_combo"] = maxi(stats["best_combo"], chain_count)
	var mult := mini(chain_count, max_combo_multiplier)
	ScoreManager.emit_signal("score_event", 0, label, world_position, true, points, float(mult))
	emit_signal("combo_changed", chain_count, chain_points, 1.0)
	if chain_count >= 2:
		Sfx.play("combo", -6.0, 1.0 + 0.06 * float(mini(chain_count, 10)))

func bank_combo() -> void:
	if chain_count <= 0:
		return
	var mult := mini(chain_count, max_combo_multiplier)
	var total := chain_points * mult
	var count := chain_count
	chain_count = 0
	chain_points = 0
	_chain_timer = 0.0
	ScoreManager.add_raw_points(total, "Style!" if mult <= 1 else "Combo x%d!" % mult, Vector3.ZERO, false, total / maxi(mult, 1), float(mult))
	emit_signal("combo_banked", count, total)
	emit_signal("combo_changed", 0, 0, 0.0)
	if count >= 3:
		Sfx.play("bank", -4.0)

## A hard crash drops the pending chain.
func drop_combo() -> void:
	if chain_count <= 0:
		return
	var lost := chain_points
	var count := chain_count
	chain_count = 0
	chain_points = 0
	_chain_timer = 0.0
	emit_signal("combo_dropped", count, lost)
	emit_signal("combo_changed", 0, 0, 0.0)

# ---------------------------------------------------------------- Fares & strikes

func register_fare() -> void:
	stats["fares"] += 1
	streak += 1
	emit_signal("streak_changed", streak)
	var new_rank := rank_index
	for i in RANKS.size():
		if stats["fares"] >= RANKS[i]["fares"]:
			new_rank = i
	if new_rank != rank_index:
		rank_index = new_rank
		emit_signal("rank_changed", rank_index, RANKS[rank_index]["name"])
		request_banner("RANK UP!", RANKS[rank_index]["name"], Color(1.0, 0.85, 0.25))
		Sfx.play("rankup", -3.0)

func get_streak_multiplier() -> float:
	return 1.0 + minf(0.1 * float(streak), 1.0)

func break_streak() -> void:
	if streak != 0:
		streak = 0
		emit_signal("streak_changed", streak)

## Returns true when the run is over.
func add_strike(reason: String) -> bool:
	strikes += 1
	break_streak()
	emit_signal("strikes_changed", strikes, max_strikes)
	if strikes >= max_strikes:
		end_run(reason)
		return true
	request_banner("STRIKE %d/%d" % [strikes, max_strikes], reason, Color(1.0, 0.3, 0.25))
	Sfx.play("strike", -2.0)
	return false

func get_rank_name() -> String:
	return RANKS[rank_index]["name"]

## Difficulty scalar that grows with rank (0 at start, 1 at top rank).
func get_difficulty() -> float:
	return float(rank_index) / float(RANKS.size() - 1)

# ---------------------------------------------------------------- Juice helpers

func request_banner(text: String, sub_text: String = "", color: Color = Color.WHITE) -> void:
	emit_signal("banner_requested", text, sub_text, color)

func shake(trauma: float) -> void:
	emit_signal("camera_shake_requested", trauma)

func record_stat_max(key: String, value: float) -> void:
	if stats.has(key):
		stats[key] = maxf(float(stats[key]), value)

func increment_stat(key: String, amount: int = 1) -> void:
	if stats.has(key):
		stats[key] += amount

# ---------------------------------------------------------------- End of run & persistence

func end_run(reason: String) -> void:
	if not run_active:
		return
	bank_combo()
	run_active = false
	game_over_reason = reason
	total_runs += 1
	var score: int = ScoreManager.score
	if score > best_score:
		best_score = score
		new_best_this_run = score > 0
	best_fares = maxi(best_fares, int(stats["fares"]))
	_save()
	emit_signal("run_ended", reason)

func abort_run() -> void:
	run_active = false

func _load_save() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	best_score = int(cfg.get_value("records", "best_score", 0))
	best_fares = int(cfg.get_value("records", "best_fares", 0))
	total_runs = int(cfg.get_value("records", "total_runs", 0))
	var music_vol: float = cfg.get_value("audio", "music", -1.0)
	var sfx_vol: float = cfg.get_value("audio", "sfx", -1.0)
	if music_vol >= 0.0:
		_apply_bus_linear("Music", music_vol)
	if sfx_vol >= 0.0:
		_apply_bus_linear("SFX", sfx_vol)

func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)
	cfg.set_value("records", "best_score", best_score)
	cfg.set_value("records", "best_fares", best_fares)
	cfg.set_value("records", "total_runs", total_runs)
	cfg.save(SAVE_PATH)

func save_audio_settings(music_linear: float, sfx_linear: float) -> void:
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)
	cfg.set_value("audio", "music", music_linear)
	cfg.set_value("audio", "sfx", sfx_linear)
	cfg.save(SAVE_PATH)

func _apply_bus_linear(bus_name: String, linear: float) -> void:
	var bus := AudioServer.get_bus_index(bus_name)
	if bus < 0:
		return
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(linear, 0.0001)))
	AudioServer.set_bus_mute(bus, linear <= 0.0001)

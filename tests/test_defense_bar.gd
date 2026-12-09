extends SceneTree

# Run with: godot --headless --path . --script res://tests/test_defense_bar.gd


func _initialize() -> void:
	_run_tests()
	print("DefenseBar timing evaluation tests passed.")
	quit()


func _run_tests() -> void:
	var center := 0.60
	var width := 0.20 # half_w = 0.10 -> zóna [0.50, 0.70], crit [0.58, 0.62]
	var crit_ratio := 0.20

	# Přesný střed -> CRITICAL, distance = 0.0, signed_offset = 0.0
	var exact := DefenseBar.evaluate_timing(0.60, center, width, crit_ratio)
	assert(exact["outcome"] == DefenseBar.Outcome.CRITICAL)
	assert(exact["defended"] == true)
	assert(exact["is_critical"] == true)
	assert(is_equal_approx(exact["normalized_distance"], 0.0))
	assert(is_equal_approx(exact["signed_offset"], 0.0))

	# Uvnitř crit zóny vlevo -> CRITICAL, záporný signed_offset
	var crit_early := DefenseBar.evaluate_timing(0.585, center, width, crit_ratio)
	assert(crit_early["outcome"] == DefenseBar.Outcome.CRITICAL)
	assert(crit_early["signed_offset"] < 0.0)
	assert(crit_early["normalized_distance"] <= crit_ratio)

	# Uvnitř běžné zóny vpravo -> SUCCESS, kladný signed_offset
	var normal_late := DefenseBar.evaluate_timing(0.66, center, width, crit_ratio)
	assert(normal_late["outcome"] == DefenseBar.Outcome.SUCCESS)
	assert(normal_late["defended"] == true)
	assert(normal_late["is_critical"] == false)
	assert(normal_late["signed_offset"] > 0.0)
	assert(is_equal_approx(normal_late["normalized_distance"], 0.6))

	# Příliš brzy -> FAIL, normalized_distance > 1.0, záporný signed_offset
	var fail_early := DefenseBar.evaluate_timing(0.35, center, width, crit_ratio)
	assert(fail_early["outcome"] == DefenseBar.Outcome.FAIL)
	assert(fail_early["defended"] == false)
	assert(fail_early["signed_offset"] < 0.0)
	assert(fail_early["normalized_distance"] > 1.0)

	# Příliš pozdě -> FAIL, normalized_distance > 1.0, kladný signed_offset
	var fail_late := DefenseBar.evaluate_timing(0.85, center, width, crit_ratio)
	assert(fail_late["outcome"] == DefenseBar.Outcome.FAIL)
	assert(fail_late["defended"] == false)
	assert(fail_late["signed_offset"] > 0.0)
	assert(fail_late["normalized_distance"] > 1.0)

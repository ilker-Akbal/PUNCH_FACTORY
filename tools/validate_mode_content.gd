extends SceneTree
## Finite pool, deterministic generation and frozen-start validation regressions.

const Generator = preload("res://scripts/core/order_generator.gd")
const Content = preload("res://tools/validate_content.gd")
const CAMPAIGN_SHA256 := "c216b51cf0466b81e2b407328fd6dd82f2750c1aa78dd3ade8d4d5d6afb8e4a0"
var failures: Array[String] = []
var timings: Array = []
var generated := 0
var pool: Array = []
var difficulty_counts := {"easy":0,"medium":0,"advanced":0}

func _initialize() -> void:
	var cold_start := Time.get_ticks_usec()
	pool = Generator.templates()
	var cold_us := Time.get_ticks_usec() - cold_start
	test_pool()
	test_daily()
	test_sequences()
	test_seed_boundaries()
	test_fallback()
	test_frozen_and_malformed()
	timings.sort()
	var max_us: int = timings.back() if not timings.is_empty() else 0
	check(cold_us < 1000000, "cold verified pool loads within one second on this headless host")
	check(max_us < 250000, "bounded generation stays below 250ms on this headless host")
	var report := {"result":"PASS" if failures.is_empty() else "FAIL", "templates":pool.size(),
		"difficulty_counts":difficulty_counts, "generated_orders":generated,
		"campaign_sha256":FileAccess.get_sha256("res://data/levels.json"),
		"content_version":Generator.CONTENT_VERSION, "generator_version":Generator.GENERATOR_VERSION,
		"candidate_limit":Generator.MAX_CANDIDATES, "cold_pool_us":cold_us, "maximum_generation_us":max_us,
		"median_generation_us":timings[timings.size()/2] if not timings.is_empty() else 0,
		"failures":failures, "engine":Engine.get_version_info().string,
		"scope":"24 full witnesses; daily locale/date/version determinism; finite difficulty/history/palette variants; fallback and corrupt frozen starts. Host timings are not device FPS or player evaluation."}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/test-results"))
	FileAccess.open("res://build/test-results/mode-content.json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	print("MODE CONTENT RESULT: ",report.result," | templates=",pool.size()," | generated=",generated," | max_us=",max_us," | failures=",failures.size())
	for failure in failures: printerr("FAIL: ",failure)
	quit(0 if failures.is_empty() else 1)

func check(ok: bool, label: String) -> void:
	if not ok: failures.append(label)

func test_pool() -> void:
	var products: Dictionary = {}
	for product: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://data/products.json")):
		products[product.id] = product
	var ids: Dictionary = {}
	var structures: Dictionary = {}
	check(pool.size() >= 24, "at least 24 verified mode templates")
	for template: Dictionary in pool:
		difficulty_counts[template.difficulty_group] += 1
		check(not ids.has(template.id) and not ids.has(template.template_id), "mode template identities are unique")
		ids[template.id] = true
		ids[template.template_id] = true
		var schema := Content.schema_errors(template, products)
		check(schema.is_empty(), "shared content schema: " + template.template_id + ": " + str(schema))
		var structure := Content.structure_key(template)
		check(not structures.has(structure), "template board/recipe structures are distinct")
		structures[structure] = true
		check(Content.replay_solution(template, template.solution).ok, "full production witness: " + template.template_id)
	for group in difficulty_counts: check(difficulty_counts[group] >= 8, "at least eight " + group + " templates")
	var validator=load("res://tools/validate_content.gd")
	var campaign=JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	var frozen=JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/v0.3.0/levels.json"))
	check(validator.identities(campaign,150)==validator.identities(frozen,150),"all campaign IDs and products remain stable")

func generated_order(mode: String, seed: String, index: int, history: Array = [], options: Dictionary = {}) -> Dictionary:
	var started := Time.get_ticks_usec()
	var order := Generator.generate(mode, seed, index, history, options)
	timings.append(Time.get_ticks_usec() - started)
	generated += 1
	check(not order.is_empty(), "generated order exists for " + mode + ":" + str(index))
	if order.is_empty(): return order
	check(Generator.validate_level(order), "derived witness validated for " + order.order_id)
	check(order == Generator.generate(mode, seed, index, history, options), "same seed/index/history/version deterministically repeats")
	check(int(order.id) >= 100001 and str(order.template_id).begins_with("mode_"), "generated order is outside campaign namespace")
	check(order.generation_attempts <= Generator.MAX_CANDIDATES, "candidate count is bounded")
	check_palette(order)
	return order

func check_palette(order: Dictionary) -> void:
	var source: Dictionary = {}
	for template: Dictionary in pool:
		if template.template_id == order.template_id: source = template; break
	check(not source.is_empty(), "palette source exists")
	if source.is_empty(): return
	var expected := source.duplicate(true)
	for row: Array in expected.board:
		for cell: Array in row:
			for index in range(cell.size()): cell[index] = order.palette[int(cell[index])-1]
	for recipe: Dictionary in expected.recipes:
		for cell: Array in recipe.cells: cell[2] = order.palette[int(cell[2])-1]
	check(order.board == expected.board and order.recipes == expected.recipes,
		"palette maps every layer and assembly recipe consistently")
	check(order.pins == source.pins and order.solution == source.solution, "palette variation preserves geometry, gravity and witness coordinates")

func test_daily() -> void:
	var before := TranslationServer.get_locale()
	for day in ["2026-12-10", "2026-12-11", "2027-01-01", "2028-02-29"]:
		TranslationServer.set_locale("tr")
		var tr: Array = Generator.daily_series(day)
		TranslationServer.set_locale("en")
		var en: Array = Generator.daily_series(day)
		check(tr == en and tr.size() == 3, "UTC day/version is independent of TR/EN")
		var products: Dictionary = {}
		var templates_seen: Dictionary = {}
		for index in range(tr.size()):
			var order: Dictionary = tr[index]
			check(order.difficulty_group == Generator.GROUPS[index], "daily easy/medium/advanced order")
			check(not products.has(order.product) and not templates_seen.has(order.template_id), "daily products and templates differ where available")
			products[order.product] = true
			templates_seen[order.template_id] = true
			check(Generator.validate_level(order), "daily series full witness")
		var next_version: Array = Generator.daily_series(day, "test-next-content")
		check(next_version == Generator.daily_series(day, "test-next-content") and next_version != tr, "content version participates in stable seed and frozen identity")
	TranslationServer.set_locale(before)

func test_sequences() -> void:
	for mode in ["endless", "rush"]:
		var history: Array = []
		var seen_advanced := false
		var seen_medium := false
		for index in range(1, 25):
			var order := generated_order(mode, "continuous-sequence", index, history)
			if order.is_empty(): continue
			check(order.difficulty_group == Generator.difficulty_for(mode, index), "difficulty boundary matches order index")
			if not history.is_empty(): check(order.template_id != history.back(), "consecutive template repeats are avoided")
			seen_advanced = seen_advanced or order.difficulty_group == "advanced"
			seen_medium = seen_medium or order.difficulty_group == "medium"
			if mode == "rush": check(order.rush_eligible and order.solution.size() >= 2 and order.solution.size() <= 4 and order.difficulty_group != "advanced", "Rush uses short eligible easy/medium only")
			history.append(order.template_id)
			history = history.slice(maxi(0, history.size()-Generator.HISTORY_LENGTH))
		check(seen_medium and (seen_advanced if mode == "endless" else not seen_advanced), "bounded late difficulty mix")

func test_seed_boundaries() -> void:
	for seed in ["", "fixed-run-seed", "2026-12-10", "İstanbul-工場"]:
		for index in [1, 5, 6, 15, 16, 17, 1000]:
			for mode in ["endless", "rush"]: generated_order(mode, seed, index)
	check(Generator.generate("campaign", "", 1).is_empty(), "campaign cannot accidentally use the mode generator")
	check(Generator.generate("daily", "", 4).is_empty() and Generator.generate("rush", "", 0).is_empty(), "invalid order indices fail without looping")

func test_fallback() -> void:
	for group in Generator.GROUPS:
		var order := generated_order("endless", "force-fallback", 17, [],
			{"difficulty_group":group,"force_candidate_failure":true})
		if order.is_empty(): continue
		check(order.generation_fallback and order.difficulty_group == group,
			"exhausted variation candidates use a verified same-group fallback")
		check(order.palette == [1,2,3,4] and order.generation_attempts == Generator.MAX_CANDIDATES,
			"fallback is the original witnessed template after at most three candidates")
	var rush := generated_order("rush", "force-rush-fallback", 6, [], {"force_candidate_failure":true})
	check(not rush.is_empty() and rush.rush_eligible and rush.solution.size() <= 4,
		"Rush fallback remains short and eligible")

func test_frozen_and_malformed() -> void:
	if pool.is_empty(): return
	var frozen: Dictionary = pool.back().duplicate(true)
	frozen.template_id = "mode_retired_template"
	frozen.content_version = "previous-content"
	frozen.generator_version = "previous-generator"
	check(Generator.validate_level(frozen), "frozen valid starts survive template retirement/content version changes")
	var bad: Array = [null, [], {}, {"id":100001}, "not-a-level"]
	var value: Dictionary = frozen.duplicate(true)
	value.board[0] = []; bad.append(value)
	value = frozen.duplicate(true); value.board[0][0] = [1,2,3]; bad.append(value)
	value = frozen.duplicate(true); value.board[0][0] = {}; bad.append(value)
	value = frozen.duplicate(true); value.board[0][0] = [0]; bad.append(value)
	value = frozen.duplicate(true); value.pins.append([8,0]); bad.append(value)
	value = frozen.duplicate(true); value.recipes[0].slots[0] = "missing-slot"; bad.append(value)
	value = frozen.duplicate(true); value.recipes[0].cells[0] = [0,0]; bad.append(value)
	value = frozen.duplicate(true); value.solution.pop_back(); bad.append(value)
	value = frozen.duplicate(true); value.solution[0].x = -1; bad.append(value)
	value = frozen.duplicate(true); value.id = 150; bad.append(value)
	value = frozen.duplicate(true); value.rush_eligible = true; bad.append(value)
	for malformed in bad: check(not Generator.validate_level(malformed), "malformed frozen start is rejected before indexed rules execute")

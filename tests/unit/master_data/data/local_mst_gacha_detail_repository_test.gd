## LocalMstGachaDetailRepository と LocalMstGachaRepository の l10n の単体テスト（SQLite を実際に使う）。
## 5 表は同梱 DB に無く、配信があるときだけ入る。テーブル欠落は readable = false、0 件は readable = true。
## 読み取り（欠落・NULL・型）と、並び・絞り込みを確かめる。
extends GdUnitTestSuite

const WORK_DIR := "user://test_gacha_detail_master/"

var _database: MasterDatabase
var _saved_locale: String = ""


func before_test() -> void:
	_remove_dir(WORK_DIR)
	_database = MasterDatabase.new()
	_saved_locale = TranslationServer.get_locale()


func after_test() -> void:
	_database.close_all()
	_remove_dir(WORK_DIR)
	TranslationServer.set_locale(_saved_locale)


## 更新 DB を開く。extra は {テーブル名: ファイル}（必須 3 テーブルは同梱用の base に入れる）。
func _open(extra: Dictionary) -> void:
	var base := WORK_DIR + "base.db"
	assert_bool(SqliteTestHelper.create_master_db(base)).is_true()
	var files := {"mst_gacha": base, "mst_unit": base, "mst_equipment": base}
	files.merge(extra)
	assert_bool(_database.open_downloaded(files)).is_true()


func _make(file: String, statements: Array) -> String:
	var path := WORK_DIR + file
	assert_bool(SqliteTestHelper.create_db(path, statements)).is_true()
	return path


## 前提: 配信に 5 表が無い（必須 3 表だけ）。操作: 5 つの取得。期待: すべて readable = false（0 件と区別できる）。
func test_missing_tables_are_unreadable() -> void:
	_open({})
	var repository := LocalMstGachaDetailRepository.new(_database)
	assert_bool(repository.costs("g1").readable).is_false()
	assert_bool(repository.rarity_rates("g1").readable).is_false()
	assert_bool(repository.steps("g1").readable).is_false()
	assert_bool(repository.step_bonuses("s1").readable).is_false()
	assert_bool(repository.bonus_contents("b1").readable).is_false()


## 前提: mst_gacha_cost はあるが、対象のガチャの行が 0 件。操作: costs。期待: readable = true・0 件。
func test_zero_rows_is_readable() -> void:
	var path := _make(
		"cost.db",
		[
			(
				"CREATE TABLE mst_gacha_cost (id TEXT, mst_gacha_id TEXT, draw_count INTEGER, "
				+ "cost_type TEXT, cost_mst_id TEXT, cost_amount INTEGER, is_active INTEGER)"
			),
			"INSERT INTO mst_gacha_cost VALUES ('c1', 'other', 1, 'diamond', NULL, 100, 1)",
		]
	)
	_open({"mst_gacha_cost": path})
	var result := LocalMstGachaDetailRepository.new(_database).costs("g1")
	assert_bool(result.readable).is_true()
	assert_int(result.count()).is_equal(0)


## 前提: 消費の行（id 逆順で入れる。NULL の cost_mst_id・is_active 0 を含む）。操作: costs("g1")。
## 期待: id 昇順で、そのガチャの行だけ。NULL は空文字、is_active は真偽値、数値は int。
func test_reads_costs_in_id_order_with_nulls() -> void:
	var path := _make(
		"cost.db",
		[
			(
				"CREATE TABLE mst_gacha_cost (id TEXT, mst_gacha_id TEXT, draw_count INTEGER, "
				+ "cost_type TEXT, cost_mst_id TEXT, cost_amount INTEGER, is_active INTEGER)"
			),
			"INSERT INTO mst_gacha_cost VALUES ('c2', 'g1', 10, 'item', 'ticket', 1, 0)",
			"INSERT INTO mst_gacha_cost VALUES ('c1', 'g1', 1, 'diamond', NULL, 150, 1)",
			"INSERT INTO mst_gacha_cost VALUES ('c3', 'g2', 1, 'diamond', NULL, 1, 1)",
		]
	)
	_open({"mst_gacha_cost": path})
	var result := LocalMstGachaDetailRepository.new(_database).costs("g1")
	assert_int(result.costs.size()).is_equal(2)
	var first := result.costs[0]
	assert_str(first.id).is_equal("c1")
	assert_int(first.draw_count).is_equal(1)
	assert_str(first.cost_type).is_equal("diamond")
	assert_str(first.cost_mst_id).is_empty()
	assert_int(first.cost_amount).is_equal(150)
	assert_bool(first.is_active).is_true()
	assert_str(result.costs[1].cost_mst_id).is_equal("ticket")
	assert_bool(result.costs[1].is_active).is_false()


## 前提: 古い配信で is_active・cost_amount の列が無い消費の表。操作: costs。
## 期待: 読めて（readable）、欠けた列は既定値（is_active 偽・cost_amount 0）。
func test_missing_columns_use_defaults() -> void:
	var path := _make(
		"cost.db",
		[
			"CREATE TABLE mst_gacha_cost (id TEXT, mst_gacha_id TEXT, draw_count INTEGER, cost_type TEXT)",
			"INSERT INTO mst_gacha_cost VALUES ('c1', 'g1', 1, 'diamond')",
		]
	)
	_open({"mst_gacha_cost": path})
	var result := LocalMstGachaDetailRepository.new(_database).costs("g1")
	assert_bool(result.readable).is_true()
	assert_bool(result.costs[0].is_active).is_false()
	assert_int(result.costs[0].cost_amount).is_equal(0)


## 前提: 排出率・ステップの行。操作: rarity_rates・steps。
## 期待: 排出率は rarity 降順、ステップは step_number 昇順。rate は 1/10000 のまま読む。
func test_reads_rates_and_steps_in_order() -> void:
	var rate_path := _make(
		"rate.db",
		[
			"CREATE TABLE mst_gacha_rarity_rate (id TEXT, mst_gacha_id TEXT, rarity INTEGER, rate INTEGER)",
			"INSERT INTO mst_gacha_rarity_rate VALUES ('r1', 'g1', 1, 7000)",
			"INSERT INTO mst_gacha_rarity_rate VALUES ('r2', 'g1', 5, 300)",
			"INSERT INTO mst_gacha_rarity_rate VALUES ('r3', 'g1', 3, NULL)",
		]
	)
	var step_path := _make(
		"step.db",
		[
			(
				"CREATE TABLE mst_gacha_step (id TEXT, mst_gacha_id TEXT, step_number INTEGER, "
				+ "draw_count INTEGER, is_loop_start INTEGER, is_active INTEGER)"
			),
			"INSERT INTO mst_gacha_step VALUES ('s2', 'g1', 2, 10, 0, 1)",
			"INSERT INTO mst_gacha_step VALUES ('s1', 'g1', 1, 1, 1, 1)",
		]
	)
	_open({"mst_gacha_rarity_rate": rate_path, "mst_gacha_step": step_path})
	var repository := LocalMstGachaDetailRepository.new(_database)
	var rates := repository.rarity_rates("g1").rarity_rates
	(
		assert_array(rates.map(func(r: MstGachaRarityRate) -> int: return r.rarity))
		. contains_exactly([5, 3, 1])
	)
	assert_int(rates[0].rate).is_equal(300)
	assert_int(rates[1].rate).is_equal(0)
	var steps := repository.steps("g1").steps
	(
		assert_array(steps.map(func(s: MstGachaStep) -> int: return s.step_number))
		. contains_exactly([1, 2])
	)
	assert_int(steps[1].draw_count).is_equal(10)
	assert_bool(steps[0].is_active).is_true()


## 前提: 確定枠の設定と候補（sort_order 逆順で入れる）。操作: step_bonuses・bonus_contents。
## 期待: 候補は sort_order 昇順。id（送る候補 ID）・content_quantity・amount・is_active を読む。NULL の数量は 0。
func test_reads_bonus_and_contents() -> void:
	var bonus_path := _make(
		"bonus.db",
		[
			(
				"CREATE TABLE mst_gacha_step_bonus (id TEXT, mst_gacha_step_id TEXT, position INTEGER, "
				+ "selection_type TEXT, is_active INTEGER)"
			),
			"INSERT INTO mst_gacha_step_bonus VALUES ('b1', 's1', 0, 'choice', 1)",
			"INSERT INTO mst_gacha_step_bonus VALUES ('b2', 's2', 0, NULL, 1)",
		]
	)
	var content_path := _make(
		"content.db",
		[
			(
				"CREATE TABLE mst_gacha_step_bonus_content (id TEXT, mst_gacha_step_bonus_id TEXT, "
				+ "content_type TEXT, content_mst_id TEXT, content_quantity INTEGER, amount INTEGER, "
				+ "sort_order INTEGER, is_active INTEGER)"
			),
			"INSERT INTO mst_gacha_step_bonus_content VALUES ('k2', 'b1', 'item', 'gem', 5, 2, 2, 1)",
			"INSERT INTO mst_gacha_step_bonus_content VALUES ('k1', 'b1', 'unit', 'u1', NULL, 1, 1, 1)",
		]
	)
	_open({"mst_gacha_step_bonus": bonus_path, "mst_gacha_step_bonus_content": content_path})
	var repository := LocalMstGachaDetailRepository.new(_database)
	var bonuses := repository.step_bonuses("s1").step_bonuses
	assert_int(bonuses.size()).is_equal(1)
	assert_str(bonuses[0].selection_type).is_equal("choice")
	assert_str(repository.step_bonuses("s2").step_bonuses[0].selection_type).is_empty()
	var contents := repository.bonus_contents("b1").bonus_contents
	(
		assert_array(contents.map(func(c: MstGachaStepBonusContent) -> String: return c.id))
		. contains_exactly(["k1", "k2"])
	)
	assert_int(contents[0].content_quantity).is_equal(0)
	assert_int(contents[1].content_quantity).is_equal(5)
	assert_int(contents[1].amount).is_equal(2)
	assert_str(contents[1].content_mst_id).is_equal("gem")


## 前提: mst_gacha と mst_gacha__l10n（ja・en。タイトルの NULL・行なしを含む）。
## 操作: ロケールごとに get_all・get_by_id。期待: 言語の title・description が入り、行なし・NULL は空文字。
func test_gacha_l10n_title_and_description() -> void:
	var path := _make(
		"gacha.db",
		[
			(
				"CREATE TABLE mst_gacha (deploy_key INTEGER, id TEXT PRIMARY KEY, sort_desc INTEGER, "
				+ "is_active INTEGER, start_at TEXT, end_at TEXT, daily_limit INTEGER, has_step_up INTEGER)"
			),
			"INSERT INTO mst_gacha VALUES (1, 'g1', 2, 1, NULL, NULL, 0, 0)",
			"INSERT INTO mst_gacha VALUES (1, 'g2', 1, 1, NULL, NULL, 0, 0)",
			(
				"CREATE TABLE mst_gacha__l10n (deploy_key INTEGER, mst_gacha_id TEXT, language TEXT, "
				+ "title TEXT, description TEXT)"
			),
			"INSERT INTO mst_gacha__l10n VALUES (1, 'g1', 'ja', 'ノーマル', '説明')",
			"INSERT INTO mst_gacha__l10n VALUES (1, 'g1', 'en', 'Normal', NULL)",
			"INSERT INTO mst_gacha__l10n VALUES (1, 'g2', 'en', NULL, NULL)",
		]
	)
	var files := {"mst_gacha": path, "mst_unit": path, "mst_equipment": path}
	assert_bool(SqliteTestHelper.create_master_db(WORK_DIR + "u.db")).is_true()
	files["mst_unit"] = WORK_DIR + "u.db"
	files["mst_equipment"] = WORK_DIR + "u.db"
	assert_bool(_database.open_downloaded(files)).is_true()

	TranslationServer.set_locale("ja")
	var repository := LocalMstGachaRepository.new(_database)
	var all := repository.get_all()
	assert_int(all.size()).is_equal(2)
	assert_str(all[0].title).is_equal("ノーマル")
	assert_str(all[0].description).is_equal("説明")
	assert_str(all[1].title).is_empty()
	assert_str(repository.get_by_id("g1").title).is_equal("ノーマル")
	TranslationServer.set_locale("en")
	assert_str(repository.get_by_id("g1").title).is_equal("Normal")
	assert_str(repository.get_by_id("g1").description).is_empty()
	assert_str(repository.get_by_id("g2").title).is_empty()


## 前提: l10n の表が無い同梱 DB。操作: get_all・get_by_id。期待: 行は引け、title・description は空文字（落ちない）。
func test_gacha_without_l10n_table_has_empty_title() -> void:
	_open({})
	var repository := LocalMstGachaRepository.new(_database)
	assert_int(repository.get_all().size()).is_equal(1)
	assert_str(repository.get_by_id("g1").title).is_empty()


func _remove_dir(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for file_name in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path + file_name)
	DirAccess.remove_absolute(path)

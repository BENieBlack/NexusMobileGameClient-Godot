## LocalGachaStateRepository（メモリの保持）の単体テスト。置き換え・1 行の置き換え・破棄を確かめる。
extends GdUnitTestSuite


## 前提: a を保持。操作: a の行で upsert・b で upsert。期待: a は置き換わり、b は末尾に追加される。
func test_upsert_replaces_or_appends() -> void:
	var state := LocalGachaStateRepository.new()
	state.replace_all([TrxGacha.new("a", 1, 1)], "")
	state.upsert(TrxGacha.new("a", 2, 5))
	state.upsert(TrxGacha.new("b"))
	assert_int(state.list().size()).is_equal(2)
	assert_int(state.find("a").daily_draw_count).is_equal(5)
	assert_str(state.list()[1].mst_gacha_id).is_equal("b")


## 前提: 保持あり。操作: clear。期待: 行も daily_reset_at も空（別のプレイヤーの状態を残さない）。
func test_clear_empties_everything() -> void:
	var state := LocalGachaStateRepository.new()
	state.replace_all([TrxGacha.new("a")], "x")
	state.clear()
	assert_array(state.list()).is_empty()
	assert_str(state.daily_reset_at()).is_empty()
	assert_object(state.find("a")).is_null()


## 前提: 渡した配列。操作: replace_all のあとで元の配列を変える。期待: 保持は影響を受けない。
func test_replace_all_copies_input() -> void:
	var state := LocalGachaStateRepository.new()
	var rows: Array[TrxGacha] = [TrxGacha.new("a")]
	state.replace_all(rows, "")
	rows.clear()
	assert_int(state.list().size()).is_equal(1)


## 前提: a・b・c を保持。操作: b を remove。期待: b だけが消え、a・c の並びと値は変わらない。
func test_remove_drops_only_that_row() -> void:
	var state := LocalGachaStateRepository.new()
	state.replace_all([TrxGacha.new("a", 1, 1), TrxGacha.new("b"), TrxGacha.new("c", 2, 3)], "x")
	state.remove("b")
	assert_int(state.list().size()).is_equal(2)
	assert_object(state.find("b")).is_null()
	assert_str(state.list()[0].mst_gacha_id).is_equal("a")
	assert_int(state.find("c").daily_draw_count).is_equal(3)
	assert_str(state.daily_reset_at()).is_equal("x")


## 前提: a を保持。操作: 保持に無い id を remove。期待: 何も起きない（落ちない・a は残る）。
func test_remove_unknown_id_is_noop() -> void:
	var state := LocalGachaStateRepository.new()
	state.replace_all([TrxGacha.new("a")], "")
	state.remove("zzz")
	assert_int(state.list().size()).is_equal(1)

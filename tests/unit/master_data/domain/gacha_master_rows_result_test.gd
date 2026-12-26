## GachaMasterRowsResult（ガチャの詳細マスターを引いた結果）の単体テスト。
## 「読めない」と「読めた 0 件」の区別と、件数を確かめる。
extends GdUnitTestSuite


## 前提: 読めなかった結果。操作: unreadable()。期待: readable は偽で、どの配列も空・件数 0。
func test_unreadable_is_not_readable_and_empty() -> void:
	var result := GachaMasterRowsResult.unreadable()
	assert_bool(result.readable).is_false()
	assert_int(result.count()).is_equal(0)
	assert_array(result.costs).is_empty()


## 前提: 読めたが 0 件。操作: of_costs([])。期待: readable は真で件数 0（読めない結果と区別できる）。
func test_zero_rows_is_readable() -> void:
	var rows: Array[MstGachaCost] = []
	var result := GachaMasterRowsResult.of_costs(rows)
	assert_bool(result.readable).is_true()
	assert_int(result.count()).is_equal(0)


## 前提: 2 件の行。操作: of_steps。期待: readable は真、steps に 2 件、件数 2。ほかの表の配列は空。
func test_count_matches_rows() -> void:
	var rows: Array[MstGachaStep] = [MstGachaStep.new(), MstGachaStep.new()]
	var result := GachaMasterRowsResult.of_steps(rows)
	assert_bool(result.readable).is_true()
	assert_int(result.steps.size()).is_equal(2)
	assert_int(result.count()).is_equal(2)
	assert_array(result.rarity_rates).is_empty()

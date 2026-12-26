## ApplyLoginGachaUseCase の単体テスト。login のたびに保持を全量置き換える（5-2）ことを確かめる。
extends GdUnitTestSuite

var _state: LocalGachaStateRepository
var _use_case: ApplyLoginGachaUseCase


func before_test() -> void:
	_state = LocalGachaStateRepository.new()
	_use_case = ApplyLoginGachaUseCase.new(_state)


## 前提: 空の保持。操作: 2 件と daily_reset_at を渡す。期待: 保持に 2 件と daily_reset_at が入る。
func test_stores_rows_and_daily_reset_at() -> void:
	var rows: Array[TrxGacha] = [TrxGacha.new("a", 2), TrxGacha.new("b")]
	_use_case.handle(rows, "2026-12-24T00:00:00+00:00")
	assert_int(_state.list().size()).is_equal(2)
	assert_int(_state.find("a").current_step).is_equal(2)
	assert_str(_state.daily_reset_at()).is_equal("2026-12-24T00:00:00+00:00")


## 前提: 前回の login で a・b を保持。操作: c だけの応答（b が無い）。
## 期待: a・b は残らず c だけに置き換わる（開催が終わったガチャは一覧から消える。部分更新しない）。
func test_replaces_all_rows() -> void:
	_use_case.handle([TrxGacha.new("a"), TrxGacha.new("b")], "x")
	_use_case.handle([TrxGacha.new("c")], "y")
	assert_int(_state.list().size()).is_equal(1)
	assert_object(_state.find("a")).is_null()
	assert_str(_state.daily_reset_at()).is_equal("y")


## 前提: 前回の login で 1 件を保持。操作: キーの無かった応答（空の配列・空の daily_reset_at）。
## 期待: 現状維持ではなく、空に置き換わる（login のたびに全量。updated_resources とは違う）。
func test_empty_response_clears_previous() -> void:
	_use_case.handle([TrxGacha.new("a")], "x")
	var none: Array[TrxGacha] = []
	_use_case.handle(none, "")
	assert_array(_state.list()).is_empty()
	assert_str(_state.daily_reset_at()).is_empty()

## DrawGachaUseCase の単体テスト。偽の draw API と本物のメモリの保持で、成功時の反映（所持・ガチャの状態）と、
## 失敗時に何も触らないことを確かめる。
extends GdUnitTestSuite

var _api: FakeGachaRepositories.FakeGacha
var _state: LocalGachaStateRepository
var _player: LocalPlayerRepository
var _use_case: DrawGachaUseCase


func before_test() -> void:
	_api = FakeGachaRepositories.FakeGacha.new()
	_state = LocalGachaStateRepository.new()
	_player = LocalPlayerRepository.new()
	(
		_player
		. replace(
			(
				PlayerFixtures
				. state(
					{
						"sys_player": {"my_id": "abc"},
						"trx_diamond": {"platform": "Apple", "paid_amount": 500},
						"trx_item_list": [{"mst_item_id": "potion", "free_amount": 3}],
					}
				)
			)
		)
	)
	_state.replace_all([TrxGacha.new("g1", 1, 0, 0)], "")
	_use_case = DrawGachaUseCase.new(_api, _state, ApplyUpdatedResourcesUseCase.new(_player))


func _success(trx_gacha: TrxGacha) -> DrawGachaResult:
	var updated := (
		UpdatedResourcesResponse
		. from_variant(
			{
				"trx_diamond": {"platform": "Apple", "paid_amount": 350},
				"trx_item_list": [{"mst_item_id": "potion", "free_amount": 4}],
			}
		)
	)
	var prizes: Array[GachaPrize] = [GachaPrize.new("item", "potion", 1, 1)]
	return DrawGachaResult.new(null, prizes, GachaNextStep.new(2, 10), trx_gacha, updated)


func _failure(code: int, kind: AppError.Kind = AppError.Kind.BUSINESS) -> DrawGachaResult:
	var error := AppError.new(kind)
	error.error_code = code
	return DrawGachaResult.new(error)


## 前提: 成功の応答（所持の更新・trx_gacha 付き）。操作: handle("g1", 1, "cand", "key")。
## 期待: 引数をそのまま API へ渡し、所持が更新され、ガチャの行が trx_gacha に置き換わり、景品と次のステップを返す。
func test_success_applies_resources_and_replaces_state() -> void:
	_api.result = _success(TrxGacha.new("g1", 2, 1, 1, false, "2026-12-24T00:00:00+00:00"))
	var result := await _use_case.handle("g1", 1, "cand", "key")

	assert_bool(result.ok).is_true()
	assert_int(result.prizes.size()).is_equal(1)
	assert_int(result.next_step.step_number).is_equal(2)
	assert_int(_api.calls.size()).is_equal(1)
	assert_str(_api.calls[0]["key"]).is_equal("key")
	assert_str(_api.calls[0]["candidate"]).is_equal("cand")
	assert_int(_api.calls[0]["count"]).is_equal(1)
	assert_int(_player.current().diamond.paid_amount).is_equal(350)
	assert_int(_player.current().items[0].free_amount).is_equal(4)
	assert_int(_state.find("g1").current_step).is_equal(2)
	assert_int(_state.find("g1").daily_draw_count).is_equal(1)


## 前提: 保持に無いガチャの trx_gacha。操作: handle。期待: 追加される（他の行は残る）。
func test_success_adds_unknown_gacha_row() -> void:
	_api.result = _success(TrxGacha.new("g9", 1, 1, 1))
	await _use_case.handle("g9", 1, "", "k")
	assert_int(_state.list().size()).is_equal(2)
	assert_object(_state.find("g1")).is_not_null()
	assert_object(_state.find("g9")).is_not_null()


## 前提: 成功だが trx_gacha が無い（null）。操作: handle。
## 期待: 結果（景品）は返し、ガチャの状態は触らない。所持は更新される。
func test_missing_trx_gacha_keeps_state() -> void:
	_api.result = _success(null)
	var result := await _use_case.handle("g1", 1, "", "k")
	assert_bool(result.ok).is_true()
	assert_int(_state.find("g1").current_step).is_equal(1)
	assert_int(_state.find("g1").daily_draw_count).is_equal(0)
	assert_int(_player.current().diamond.paid_amount).is_equal(350)


## 前提: 失敗の結果（1700・19003・19004・1901・通信断）。操作: handle。
## 期待: その AppError がそのまま返り、所持・ガチャの状態は何も変わらない。
func test_failures_return_error_and_touch_nothing() -> void:
	for failure: DrawGachaResult in [
		_failure(1700),
		_failure(19003),
		_failure(19004),
		_failure(1901),
		_failure(-1, AppError.Kind.NETWORK),
	]:
		_api.result = failure
		var result := await _use_case.handle("g1", 10, "", "k")
		assert_bool(result.ok).is_false()
		assert_object(result.error).is_same(failure.error)
		assert_int(_player.current().diamond.paid_amount).is_equal(500)
		assert_int(_state.find("g1").daily_draw_count).is_equal(0)
	assert_int(GachaError.classify(_failure(19003).error)).is_equal(
		GachaError.Category.OUT_OF_PERIOD
	)


## 前提: 成功の応答だが景品が 0 件。操作: handle。
## 期待: 消費は済んでいるので反映はするが、結果は汎用の失敗（PARSE）にする。
func test_empty_prizes_is_generic_failure_after_applying() -> void:
	var result := _success(TrxGacha.new("g1", 1, 1, 1))
	result.prizes = []
	_api.result = result
	var returned := await _use_case.handle("g1", 1, "", "k")
	assert_bool(returned.ok).is_false()
	assert_int(returned.error.kind).is_equal(AppError.Kind.PARSE)
	assert_bool(returned.applied).is_true()
	assert_int(_player.current().diamond.paid_amount).is_equal(350)
	assert_int(_state.find("g1").daily_draw_count).is_equal(1)

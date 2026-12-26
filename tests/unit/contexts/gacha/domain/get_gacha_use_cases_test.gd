## GetGachaListUseCase・GetGachaDetailUseCase の単体テスト（表示値。通信しない。引けるかは表示専用）。
extends GdUnitTestSuite

var _state: LocalGachaStateRepository
var _mst: FakeGachaRepositories.FakeMstGacha
var _detail: FakeGachaRepositories.FakeDetail
var _items: FakeGachaRepositories.FakeMstItem
var _player: LocalPlayerRepository
var _list: GetGachaListUseCase
var _detail_use_case: GetGachaDetailUseCase


func before_test() -> void:
	_state = LocalGachaStateRepository.new()
	_mst = FakeGachaRepositories.FakeMstGacha.new()
	_detail = FakeGachaRepositories.FakeDetail.new()
	_items = FakeGachaRepositories.FakeMstItem.new()
	_player = LocalPlayerRepository.new()
	(
		_player
		. replace(
			(
				PlayerFixtures
				. state(
					{
						"sys_player": {"my_id": "abc"},
						"trx_diamond": {"platform": "Apple", "paid_amount": 100},
						"trx_item_list":
						[{"mst_item_id": "ticket", "free_amount": 1, "paid_amount": 1}],
					}
				)
			)
		)
	)
	_list = GetGachaListUseCase.new(_state, _mst)
	_detail_use_case = GetGachaDetailUseCase.new(
		_state, _mst, _detail, _items, GetOwnedAmountUseCase.new(_player)
	)


func _hold(rows: Array[TrxGacha]) -> void:
	_state.replace_all(rows, "")


# --- 一覧 ---


## 前提: マスターが g_low（sort_desc の後ろ）・g_high の順（get_all の順）、保持は逆順で 2 件。操作: handle。
## 期待: マスターの並びで出る（サーバーの並びに依存しない）。タイトル・ステップ・日次が入る。
func test_list_follows_master_order() -> void:
	_mst.rows = [
		FakeGachaRepositories.mst_gacha("g_high", 10),
		FakeGachaRepositories.mst_gacha("g_low", 0, true),
	]
	_hold([TrxGacha.new("g_low", 2, 0), TrxGacha.new("g_high", 1, 4)])
	var rows := _list.handle()
	assert_int(rows.size()).is_equal(2)
	assert_str(rows[0].mst_gacha_id).is_equal("g_high")
	assert_str(rows[0].title).is_equal("title_g_high")
	assert_int(rows[0].daily_draw_count).is_equal(4)
	assert_bool(rows[0].has_daily_limit()).is_true()
	assert_int(rows[0].daily_remaining()).is_equal(6)
	assert_bool(rows[1].has_step_up).is_true()
	assert_int(rows[1].current_step).is_equal(2)
	assert_int(rows[1].daily_remaining()).is_equal(-1)


## 前提: 保持にあってマスターに無い・マスターにあって保持に無い・is_delete・マスターが無効。操作: handle。
## 期待: どれも出さない。
func test_list_excludes_missing_deleted_and_inactive() -> void:
	_mst.rows = [
		FakeGachaRepositories.mst_gacha("ok"),
		FakeGachaRepositories.mst_gacha("not_held"),
		FakeGachaRepositories.mst_gacha("deleted"),
		FakeGachaRepositories.mst_gacha("inactive", 0, false, false),
	]
	_hold(
		[
			TrxGacha.new("ok"),
			TrxGacha.new("no_master"),
			TrxGacha.new("deleted", 1, 0, 0, true),
			TrxGacha.new("inactive"),
		]
	)
	var rows := _list.handle()
	assert_int(rows.size()).is_equal(1)
	assert_str(rows[0].mst_gacha_id).is_equal("ok")


## 前提: 開催期間が過去・未来のマスター（start_at・end_at）。操作: handle。期待: 端末の時刻で除外しない（出る）。
func test_list_does_not_filter_by_device_time() -> void:
	var past := FakeGachaRepositories.mst_gacha("past")
	past.start_at = "2000-01-01 00:00:00"
	past.end_at = "2000-01-02 00:00:00"
	var future := FakeGachaRepositories.mst_gacha("future")
	future.start_at = "2999-01-01 00:00:00"
	_mst.rows = [past, future]
	_hold([TrxGacha.new("past"), TrxGacha.new("future")])
	assert_int(_list.handle().size()).is_equal(2)


## 前提: 保持が空（旧サーバー・ガチャ無し）。期待: 空の配列。
func test_list_is_empty_without_state() -> void:
	_mst.rows = [FakeGachaRepositories.mst_gacha("g1")]
	assert_array(_list.handle()).is_empty()


# --- 詳細 ---


func _costs(rows: Array[MstGachaCost]) -> void:
	_detail.cost_result = GachaMasterRowsResult.of_costs(rows)


## 前提: 1 回 150・10 回 1500 のダイヤ消費、所持はダイヤ 100（有償）。操作: handle("g1")。
## 期待: 1 回・10 回のボタン（回数昇順）で、所持 100 では両方「足りない」。タイトル・説明が入る。
func test_detail_options_and_shortage() -> void:
	_mst.rows = [FakeGachaRepositories.mst_gacha("g1")]
	_hold([TrxGacha.new("g1")])
	_costs(
		[
			FakeGachaRepositories.cost("c10", 10, "diamond", 1500),
			FakeGachaRepositories.cost("c1", 1, "diamond", 150),
		]
	)
	var detail := _detail_use_case.handle("g1")
	assert_str(detail.title).is_equal("title_g1")
	assert_str(detail.description).is_equal("desc_g1")
	assert_bool(detail.costs_readable).is_true()
	assert_int(detail.options.size()).is_equal(2)
	assert_int(detail.options[0].draw_count).is_equal(1)
	assert_int(detail.options[0].owned_amount).is_equal(100)
	assert_int(detail.options[0].block_reason).is_equal(GachaBlockReason.Reason.SHORT_OF_COST)
	assert_bool(detail.options[1].can_draw()).is_false()


## 前提: 所持ダイヤ 100 に対し消費 100。操作: handle。期待: 引ける（NONE）。
func test_detail_enough_cost_can_draw() -> void:
	_mst.rows = [FakeGachaRepositories.mst_gacha("g1")]
	_hold([TrxGacha.new("g1")])
	_costs([FakeGachaRepositories.cost("c1", 1, "diamond", 100)])
	assert_bool(_detail_use_case.handle("g1").options[0].can_draw()).is_true()


## 前提: 日次の上限 10 で 9 回引いた、所持は十分。操作: handle。
## 期待: 1 回は引ける、10 連は上限（残り 1 回で 10 連は不可）。
func test_detail_daily_limit() -> void:
	_mst.rows = [FakeGachaRepositories.mst_gacha("g1", 10)]
	_hold([TrxGacha.new("g1", 1, 9)])
	_costs(
		[
			FakeGachaRepositories.cost("c1", 1, "paid_diamond", 1),
			FakeGachaRepositories.cost("c10", 10, "paid_diamond", 10),
		]
	)
	var detail := _detail_use_case.handle("g1")
	assert_bool(detail.options[0].can_draw()).is_true()
	assert_int(detail.options[1].block_reason).is_equal(GachaBlockReason.Reason.DAILY_LIMIT)
	assert_bool(detail.has_daily_limit()).is_true()


## 前提: item 消費（ticket を 2 枚。所持は 1 + 1 = 2）とアイテム名のマスター、同じ回数の 2 行（id 昇順の先頭を使う）・無効な行。
## 操作: handle。期待: 名前が入り、所持 2 で足りる。同じ回数は先頭 1 行、無効な行は除く。
func test_detail_item_cost_name_first_row_and_inactive() -> void:
	_mst.rows = [FakeGachaRepositories.mst_gacha("g1")]
	_hold([TrxGacha.new("g1")])
	_items.names = {"ticket": "ガチャチケット"}
	var inactive := FakeGachaRepositories.cost("c0", 10, "diamond", 1)
	inactive.is_active = false
	_costs(
		[
			inactive,
			FakeGachaRepositories.cost("c1", 1, "item", 2, "ticket"),
			FakeGachaRepositories.cost("c2", 1, "diamond", 1),
		]
	)
	var detail := _detail_use_case.handle("g1")
	assert_int(detail.options.size()).is_equal(1)
	assert_str(detail.options[0].cost_item_name).is_equal("ガチャチケット")
	assert_int(detail.options[0].owned_amount).is_equal(2)
	assert_bool(detail.options[0].can_draw()).is_true()


## 前提: ステップ式で現在のステップ 2（draw_count 10）、消費は 1 回・10 回。操作: handle。
## 期待: 10 回のボタンだけ。ステップの行が読めない・現在のステップが無いときはボタンを出さない。
func test_detail_step_up_shows_only_current_step_count() -> void:
	_mst.rows = [FakeGachaRepositories.mst_gacha("g1", 0, true)]
	_hold([TrxGacha.new("g1", 2)])
	_costs(
		[
			FakeGachaRepositories.cost("c1", 1, "diamond", 1),
			FakeGachaRepositories.cost("c10", 10, "diamond", 10),
		]
	)
	var step1 := MstGachaStep.new()
	step1.step_number = 1
	step1.draw_count = 1
	step1.is_active = true
	var step2 := MstGachaStep.new()
	step2.step_number = 2
	step2.draw_count = 10
	step2.is_active = true
	var steps: Array[MstGachaStep] = [step1, step2]
	_detail.step_result = GachaMasterRowsResult.of_steps(steps)
	var detail := _detail_use_case.handle("g1")
	assert_int(detail.options.size()).is_equal(1)
	assert_int(detail.options[0].draw_count).is_equal(10)
	assert_int(detail.current_step).is_equal(2)

	_detail.step_result = GachaMasterRowsResult.unreadable()
	assert_array(_detail_use_case.handle("g1").options).is_empty()
	step2.is_active = false
	_detail.step_result = GachaMasterRowsResult.of_steps(steps)
	assert_array(_detail_use_case.handle("g1").options).is_empty()


## 前提: 消費のマスターが読めない・排出率が読めない。操作: handle。
## 期待: costs_readable・rates_readable が偽、ボタンなし（推測で埋めない）。ガチャ自体の情報は返る。
func test_detail_unreadable_masters() -> void:
	_mst.rows = [FakeGachaRepositories.mst_gacha("g1")]
	_hold([TrxGacha.new("g1")])
	var detail := _detail_use_case.handle("g1")
	assert_bool(detail.costs_readable).is_false()
	assert_bool(detail.rates_readable).is_false()
	assert_array(detail.options).is_empty()
	assert_str(detail.title).is_equal("title_g1")
	# 読めたが 0 件の排出率も、表示できない扱い
	var none: Array[MstGachaRarityRate] = []
	_detail.rate_result = GachaMasterRowsResult.of_rarity_rates(none)
	assert_bool(_detail_use_case.handle("g1").rates_readable).is_false()


## 前提: 排出率 rarity 5=300・4=50（rarity 降順で返る）。操作: handle。期待: 3%・0.5% が rate そのままの値とともに並ぶ。
func test_detail_rates_are_converted_not_computed() -> void:
	_mst.rows = [FakeGachaRepositories.mst_gacha("g1")]
	_hold([TrxGacha.new("g1")])
	var high := MstGachaRarityRate.new()
	high.rarity = 5
	high.rate = 300
	var low := MstGachaRarityRate.new()
	low.rarity = 4
	low.rate = 50
	var rows: Array[MstGachaRarityRate] = [high, low]
	_detail.rate_result = GachaMasterRowsResult.of_rarity_rates(rows)
	var detail := _detail_use_case.handle("g1")
	assert_bool(detail.rates_readable).is_true()
	assert_str(detail.rates[0].percent_text).is_equal("3%")
	assert_int(detail.rates[0].rate).is_equal(300)
	assert_str(detail.rates[1].percent_text).is_equal("0.5%")


## 前提: 保持に無い・is_delete・マスターが無効・マスターに無い ID。操作: handle。期待: null（一覧に出ないガチャ）。
func test_detail_is_null_for_unavailable_gacha() -> void:
	_mst.rows = [
		FakeGachaRepositories.mst_gacha("g1"),
		FakeGachaRepositories.mst_gacha("off", 0, false, false),
		FakeGachaRepositories.mst_gacha("del"),
	]
	_hold([TrxGacha.new("off"), TrxGacha.new("del", 1, 0, 0, true), TrxGacha.new("nomaster")])
	for id in ["g1", "off", "del", "nomaster", "x"]:
		assert_object(_detail_use_case.handle(id)).is_null()

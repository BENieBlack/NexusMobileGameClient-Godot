## GetGachaCandidatesUseCase・BuildGachaPrizeViewsUseCase・RemoveGachaUseCase の単体テスト
## （gacha client_design.md 1-7・1-8・4-4）。偽のマスターと本物のメモリの保持で、
## 候補の要否（selection_type = choice）・候補の並び・景品の順序・一覧からの除外を確かめる。
extends GdUnitTestSuite

var _state: LocalGachaStateRepository
var _mst: FakeGachaRepositories.FakeMstGacha
var _detail: FakeGachaRepositories.FakeDetail
var _items: FakeGachaRepositories.FakeMstItem
var _candidates: GetGachaCandidatesUseCase


func before_test() -> void:
	_state = LocalGachaStateRepository.new()
	_mst = FakeGachaRepositories.FakeMstGacha.new()
	_detail = FakeGachaRepositories.FakeDetail.new()
	_items = FakeGachaRepositories.FakeMstItem.new()
	_items.names["potion"] = "ポーション"
	_mst.rows = [FakeGachaRepositories.mst_gacha("g1", 0, true)]
	_state.replace_all([TrxGacha.new("g1", 2)], "")
	_detail.step_result = GachaMasterRowsResult.of_steps(
		[FakeGachaRepositories.step("s1", 1, 1), FakeGachaRepositories.step("s2", 2, 10)]
	)
	_detail.bonus_result = GachaMasterRowsResult.of_step_bonuses(
		[FakeGachaRepositories.bonus("b1", "choice")]
	)
	_detail.content_result = (
		GachaMasterRowsResult
		. of_bonus_contents(
			[
				FakeGachaRepositories.bonus_content("a", "potion", 3),
				FakeGachaRepositories.bonus_content("off", "x", 1, false),
				FakeGachaRepositories.bonus_content("b", "elixir"),
			]
		)
	)
	_candidates = GetGachaCandidatesUseCase.new(
		_state, _mst, _detail, GachaContentViewBuilder.new(_items)
	)


## 前提: ステップ 2 に choice の確定枠（候補 a・無効 off・b）。期待: 選択が要る。候補は有効な 2 件を並びのまま、
## id は候補の表の id、数量は content_quantity × amount、名前は mst_item（引けなければ空）。
func test_choice_bonus_requires_selection_with_active_candidates() -> void:
	var result := _candidates.handle("g1")
	assert_bool(result.needs_selection).is_true()
	assert_int(result.candidates.size()).is_equal(2)
	assert_str(result.candidates[0].candidate_id).is_equal("a")
	assert_int(result.candidates[0].amount).is_equal(3)
	assert_str(result.candidates[0].name).is_equal("ポーション")
	assert_str(result.candidates[1].candidate_id).is_equal("b")
	assert_str(result.candidates[1].name).is_empty()


## 前提: 確定枠が random・none・無効な choice・ステップなし・マスター読めない・ステップ式でない。期待: いずれも選択は要らない。
func test_no_selection_unless_active_choice_bonus_exists() -> void:
	for selection in ["random", "none"]:
		_detail.bonus_result = GachaMasterRowsResult.of_step_bonuses(
			[FakeGachaRepositories.bonus("b1", selection)]
		)
		assert_bool(_candidates.handle("g1").needs_selection).is_false()
	_detail.bonus_result = GachaMasterRowsResult.of_step_bonuses(
		[FakeGachaRepositories.bonus("b1", "choice", false)]
	)
	assert_bool(_candidates.handle("g1").needs_selection).is_false()
	_detail.bonus_result = GachaMasterRowsResult.unreadable()
	assert_bool(_candidates.handle("g1").needs_selection).is_false()
	_detail.step_result = GachaMasterRowsResult.of_steps([FakeGachaRepositories.step("s1", 1, 1)])
	assert_bool(_candidates.handle("g1").needs_selection).is_false()
	_mst.rows = [FakeGachaRepositories.mst_gacha("g1", 0, false)]
	assert_bool(_candidates.handle("g1").needs_selection).is_false()
	assert_bool(_candidates.handle("nothing").needs_selection).is_false()


## 前提: choice の確定枠はあるが、候補が読めない。期待: 選択は要る（needs_selection）が候補は空（画面が「候補を表示できません」）。
func test_unreadable_contents_still_require_selection_with_no_candidates() -> void:
	_detail.content_result = GachaMasterRowsResult.unreadable()
	var result := _candidates.handle("g1")
	assert_bool(result.needs_selection).is_true()
	assert_array(result.candidates).is_empty()


## 前提: 景品が potion・unit・potion の順で、レアリティ・確定の印つき。期待: 順序・数量・レアリティ・確定がそのまま表示値になる
## （並べ替え・合算なし）。item は名前が引け、unit は名前が空（表示側が ID ラベル）。
func test_prize_views_keep_prize_list_order() -> void:
	var builder := GachaContentViewBuilder.new(_items)
	var prizes: Array[GachaPrize] = [
		GachaPrize.new("item", "potion", 2, 3),
		GachaPrize.new("unit", "u1", 1, 5, true),
		GachaPrize.new("item", "potion", 1, 1),
	]
	var views := BuildGachaPrizeViewsUseCase.new(builder).handle(prizes)
	assert_int(views.size()).is_equal(3)
	assert_str(views[0].name).is_equal("ポーション")
	assert_str(views[1].name).is_empty()
	assert_str(views[1].icon_type).is_equal("unit")
	assert_bool(views[1].is_guaranteed).is_true()
	assert_int(views[1].rarity).is_equal(5)
	assert_int(views[2].amount).is_equal(1)


## 前提: g1・g2 を保持。操作: g1 を remove。期待: g2 は残り、保持に無いガチャを渡しても何も起きない。
func test_remove_use_case_drops_one_row() -> void:
	_state.replace_all([TrxGacha.new("g1"), TrxGacha.new("g2")], "")
	var use_case := RemoveGachaUseCase.new(_state)
	use_case.handle("g1")
	use_case.handle("zzz")
	assert_int(_state.list().size()).is_equal(1)
	assert_object(_state.find("g2")).is_not_null()

## GachaPresenter（ガチャ画面）の単体テスト（gacha_presenter_*_test.gd）の共通部品。
##
## 画面のシーンのパス・ノードのパス、偽の Repository・LoginUseCase、画面の組み立て・操作の補助。
## UseCase は本物、Repository は偽（呼び出しの引数・冪等キーを記録）。通信の途中の状態は、偽の draw・login が
## 応答を止める（hold）ことで作る。冪等キーは値を出さず「同じか・別か」だけを比べる。
## ロケールはテスト間で共有されるエンジンの状態なので、before_test で ja に固定し、after_test で元に戻す
## （エラー文は ErrorMessages が翻訳を引くため）。
class_name GachaPresenterSuite
extends GdUnitTestSuite

const SCENE := "res://contexts/gacha/presentation/gacha/gacha.tscn"
const ROOT := "Margin/Root/"
const BACK := ROOT + "Header/BackButton"
const DIAMOND := ROOT + "Header/DiamondLabel"
const ROW_LIST := ROOT + "ListArea/ListScroll/RowList"
const STATUS := ROOT + "ListArea/StatusBox/StatusLabel"
const EMPTY_BOX := ROOT + "ListArea/EmptyBox"
const EMPTY_LABEL := ROOT + "ListArea/EmptyBox/EmptyLabel"
const DETAIL_AREA := ROOT + "DetailArea"
const DETAIL := ROOT + "DetailArea/VBox/"
const DRAW1 := DETAIL + "DrawButtons/Draw1Button"
const DRAW10 := DETAIL + "DrawButtons/Draw10Button"
const DAILY := DETAIL + "DailyLabel"
const STEP := DETAIL + "StepLabel"
const SHORTAGE := DETAIL + "ShortageLabel"
const RATES_BUTTON := DETAIL + "RatesButton"
const TO_LIST := DETAIL + "BackToListButton"
const MESSAGE := ROOT + "MessageBox/MessageLabel"
const RETRY := ROOT + "MessageBox/RetryButton"
const OVERLAY := "Overlay"
const RESULT := "Overlay/Center/ResultPanel"
const CANDIDATE := "Overlay/Center/CandidatePanel"
const RATES := "Overlay/Center/RatesPanel"

var _api: GatedGacha
var _login: FakeLogin
var _state: LocalGachaStateRepository
var _mst: FakeGachaRepositories.FakeMstGacha
var _detail: FakeGachaRepositories.FakeDetail
var _items: FakeGachaRepositories.FakeMstItem
var _player: LocalPlayerRepository
var _router: ScreenTestDoubles.FakeRouter
var _saved_locale: String = ""


## draw の偽物。results を順に返し（最後の 1 件は繰り返す）、引数を記録する。hold の間は応答を止める。
class GatedGacha:
	extends GachaRepository
	signal released
	var results: Array[DrawGachaResult] = []
	var calls: Array[Dictionary] = []
	var hold: bool = false

	func release() -> void:
		hold = false
		released.emit()

	func draw(
		mst_gacha_id: String,
		draw_count: int,
		selected_candidate_id: String,
		idempotency_key: String
	) -> DrawGachaResult:
		var entry := {
			"id": mst_gacha_id,
			"count": draw_count,
			"candidate": selected_candidate_id,
			"key": idempotency_key,
		}
		calls.append(entry)
		var result: DrawGachaResult = results[0] if results.size() == 1 else results.pop_front()
		if hold:
			await released
		return result


## login の偽物。結果を順に返し（最後の 1 件は繰り返す）、キーを記録する。成功のとき on_success（保持の置き換えの代わり）を呼ぶ。
class FakeLogin:
	extends LoginUseCase
	signal released
	var results: Array[Result] = []
	var keys: Array[String] = []
	var hold: bool = false
	var on_success: Callable = Callable()

	func _init() -> void:
		super(null, null, null, null, null)

	func release() -> void:
		hold = false
		released.emit()

	func handle(idempotency_key: String = "") -> Result:
		keys.append(idempotency_key)
		var result: Result = results[0] if results.size() == 1 else results.pop_front()
		if hold:
			await released
		if result.ok and on_success.is_valid():
			on_success.call()
		return result


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	TranslationServer.set_locale(LocaleCode.DEFAULT)
	_api = GatedGacha.new()
	_login = FakeLogin.new()
	_login.results = [Result.success()]
	_state = LocalGachaStateRepository.new()
	_mst = FakeGachaRepositories.FakeMstGacha.new()
	_detail = FakeGachaRepositories.FakeDetail.new()
	_items = FakeGachaRepositories.FakeMstItem.new()
	_items.names["potion"] = "ポーション"
	_player = LocalPlayerRepository.new()
	_router = ScreenTestDoubles.FakeRouter.new()
	_set_diamond(500)
	_mst.rows = [FakeGachaRepositories.mst_gacha("g1")]
	_state.replace_all([TrxGacha.new("g1")], "")
	_detail.cost_result = GachaMasterRowsResult.of_costs(
		[
			FakeGachaRepositories.cost("c1", 1, "diamond", 150),
			FakeGachaRepositories.cost("c10", 10, "diamond", 1500)
		]
	)
	_detail.rate_result = GachaMasterRowsResult.of_rarity_rates(
		[FakeGachaRepositories.rate(5, 300), FakeGachaRepositories.rate(4, 1250)]
	)


func after_test() -> void:
	TranslationServer.set_locale(_saved_locale)


func _set_diamond(paid: int) -> void:
	(
		_player
		. replace(
			(
				PlayerFixtures
				. state(
					{
						"sys_player": {"my_id": "abc"},
						"trx_diamond": {"platform": "Apple", "paid_amount": paid},
					}
				)
			)
		)
	)


func _business(code: int) -> AppError:
	var error := AppError.new(AppError.Kind.BUSINESS)
	error.error_code = code
	return error


func _failure(error: AppError) -> DrawGachaResult:
	return DrawGachaResult.new(error)


## 成功の応答。paid は応答後の有償ダイヤ。景品は 1 件（potion）が既定。
func _success(
	paid: int, trx: TrxGacha, prizes: Array[GachaPrize] = [], next_step: GachaNextStep = null
) -> DrawGachaResult:
	var updated := UpdatedResourcesResponse.from_variant(
		{"trx_diamond": {"platform": "Apple", "paid_amount": paid}}
	)
	var list := prizes
	if list.is_empty():
		list = [GachaPrize.new("item", "potion", 1, 3)]
	return DrawGachaResult.new(null, list, next_step, trx, updated)


## ステップ式のガチャ g1（ステップ 1 は 1 回。確定枠は choice で候補 2 件）にする。
func _make_step_gacha_with_choice() -> void:
	_mst.rows = [FakeGachaRepositories.mst_gacha("g1", 0, true)]
	_detail.step_result = GachaMasterRowsResult.of_steps([FakeGachaRepositories.step("s1", 1, 1)])
	_detail.bonus_result = GachaMasterRowsResult.of_step_bonuses(
		[FakeGachaRepositories.bonus("b1", "choice")]
	)
	_detail.content_result = (
		GachaMasterRowsResult
		. of_bonus_contents(
			[
				FakeGachaRepositories.bonus_content("cand_a", "potion", 2),
				FakeGachaRepositories.bonus_content("cand_b", "elixir"),
			]
		)
	)


func _show() -> GachaPresenter:
	var builder := GachaContentViewBuilder.new(_items)
	var owned := GetOwnedAmountUseCase.new(_player)
	var screen: GachaPresenter = load(SCENE).instantiate()
	screen.setup(
		GetGachaListUseCase.new(_state, _mst),
		GetGachaDetailUseCase.new(_state, _mst, _detail, _items, owned),
		GetGachaCandidatesUseCase.new(_state, _mst, _detail, builder),
		BuildGachaPrizeViewsUseCase.new(builder),
		DrawGachaUseCase.new(_api, _state, ApplyUpdatedResourcesUseCase.new(_player)),
		RemoveGachaUseCase.new(_state),
		owned,
		_login,
		_router
	)
	screen.session_notice_sec = 0.0
	add_child(auto_free(screen))
	await get_tree().process_frame
	return screen


## 一覧を出し、g1 の詳細を開いた画面。
func _show_detail() -> GachaPresenter:
	var screen := await _show()
	_rows(screen)[0].pressed.emit()
	await get_tree().process_frame
	return screen


func _node(screen: Node, path: String) -> Node:
	return screen.get_node(path)


func _text(screen: Node, path: String) -> String:
	return (screen.get_node(path) as Label).text


func _rows(screen: Node) -> Array[Node]:
	return _node(screen, ROW_LIST).get_children().filter(
		func(n: Node) -> bool: return not n.is_queued_for_deletion()
	)


func _press(screen: Node, path: String) -> void:
	(_node(screen, path) as Button).pressed.emit()
	await get_tree().process_frame


func _is_disabled(screen: Node, path: String) -> bool:
	return (_node(screen, path) as Button).disabled

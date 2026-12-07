## ApplyLoginDataUseCase の単体テスト。メモリのみの LocalPlayerRepository を使う（偽物にするほどの中身が無い）。
## 入力は PlayerSnapshot（S5b）。辞書で書いた login 本文は PlayerFixtures で型付きにして渡す。
extends GdUnitTestSuite

var _repository: LocalPlayerRepository
var _use_case: ApplyLoginDataUseCase


func before_test() -> void:
	_repository = LocalPlayerRepository.new()
	_use_case = ApplyLoginDataUseCase.new(_repository)


func _snapshot(
	player_id: String, body: Dictionary = {}, offset: int = 0, has_server_time: bool = false
) -> PlayerSnapshot:
	var full := body.duplicate()
	full["sys_player"] = {"my_id": player_id, "level": 3}
	return PlayerFixtures.snapshot(full, offset, has_server_time)


## 前提: sys_player と所持データ 3 種。操作: handle。
## 期待: プレイヤー ID（my_id）・レベルと 3 種すべてが読み取りモデルから読める。
func test_applies_player_and_three_lists() -> void:
	var result := (
		_use_case
		. handle(
			_snapshot(
				"abc",
				{
					"trx_item_list": [{"mst_item_id": "potion"}],
					"trx_wallet_list": [{"mst_item_id": "coin"}],
					"trx_stamina_list": [{"type": "normal"}],
				}
			)
		)
	)

	assert_bool(result.ok).is_true()
	var state := _repository.current()
	assert_str(state.user_id()).is_equal("abc")
	assert_int(state.sys_player.level).is_equal(3)
	assert_int(state.items.size()).is_equal(1)
	assert_int(state.wallets.size()).is_equal(1)
	assert_int(state.staminas.size()).is_equal(1)
	assert_bool(state.is_empty()).is_false()


## 前提: 一部の一覧だけがある。操作: handle。期待: 無い一覧は空配列（読む側が「キーが無い」を気にしなくてよい）。
func test_missing_lists_are_empty() -> void:
	_use_case.handle(_snapshot("abc", {"trx_item_list": [{"mst_item_id": "potion"}]}))
	var state := _repository.current()
	assert_int(state.items.size()).is_equal(1)
	assert_array(state.wallets).is_empty()
	assert_array(state.staminas).is_empty()


## 前提: 2 回 handle（別の内容）。期待: 差分でなく全量で置き換わる。
func test_second_apply_replaces_everything() -> void:
	_use_case.handle(_snapshot("a", {"trx_item_list": [{"mst_item_id": "potion"}]}))
	_use_case.handle(_snapshot("b"))
	assert_str(_repository.current().user_id()).is_equal("b")
	assert_array(_repository.current().items).is_empty()


## 前提: データを保持。操作: clear。期待: 空の状態に戻る（セッション破棄）。
func test_clear_empties_state() -> void:
	_use_case.handle(_snapshot("a", {"trx_item_list": [{"mst_item_id": "potion"}]}))
	_repository.clear()
	assert_bool(_repository.current().is_empty()).is_true()
	assert_str(_repository.current().user_id()).is_equal("")


## 前提: trx_diamond とサーバー時刻のオフセットを持つ snapshot。操作: handle。
## 期待: PlayerState に単数の diamond とオフセットが置かれる。無い snapshot では null・0・無効。
func test_applies_diamond_and_server_time_offset() -> void:
	_use_case.handle(_snapshot("a", {"trx_diamond": {"paid_amount": 30}}, -3600, true))
	var state := _repository.current()
	assert_int(state.diamond.paid_amount).is_equal(30)
	assert_int(state.server_time_offset_seconds).is_equal(-3600)
	assert_bool(state.has_server_time).is_true()

	_use_case.handle(_snapshot("a"))
	assert_object(_repository.current().diamond).is_null()
	assert_int(_repository.current().server_time_offset_seconds).is_equal(0)
	assert_bool(_repository.current().has_server_time).is_false()


## 前提: ログイン前（sys_player なし）の状態と、ログイン後（sys_player あり。応答に sys_player が無くても既定値が入る）。
## 期待: is_empty は sys_player が無い（null）かどうかだけで決まる（diamond・一覧は見ない）。
func test_is_empty_depends_only_on_sys_player() -> void:
	assert_bool(PlayerState.new().is_empty()).is_true()
	assert_bool(PlayerState.new(null, [], [], [], TrxDiamond.new("Apple", 1)).is_empty()).is_true()
	assert_bool(PlayerState.new(SysPlayer.new("a")).is_empty()).is_false()
	_use_case.handle(PlayerSnapshot.new())
	assert_bool(_repository.current().is_empty()).is_false()
	assert_str(_repository.current().user_id()).is_equal("")

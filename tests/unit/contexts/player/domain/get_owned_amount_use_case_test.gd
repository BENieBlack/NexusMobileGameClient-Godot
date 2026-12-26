## GetOwnedAmountUseCase の単体テスト。種類（diamond・paid_diamond・item）ごとの所持量と、行なし・削除行・未ログイン。
extends GdUnitTestSuite

var _repository: LocalPlayerRepository
var _use_case: GetOwnedAmountUseCase


func before_test() -> void:
	_repository = LocalPlayerRepository.new()
	_use_case = GetOwnedAmountUseCase.new(_repository)


func _login(body: Dictionary) -> void:
	_repository.replace(PlayerFixtures.state(body))


func _body() -> Dictionary:
	return {
		"sys_player": {"my_id": "abc"},
		"trx_diamond": {"platform": "Apple", "paid_amount": 30},
		"trx_item_list":
		[
			{"mst_item_id": "free_diamond", "free_amount": 100, "paid_amount": 7},
			{"mst_item_id": "ticket", "free_amount": 2, "paid_amount": 3},
			{"mst_item_id": "gone", "free_amount": 9, "paid_amount": 9, "is_delete": true},
		],
	}


## 前提: 有償ダイヤ 30・無償ダイヤ 100（trx_item の free_diamond）。操作: diamond・paid_diamond。
## 期待: diamond は合計 130（trx_item の有償は足さない）、paid_diamond は 30。
func test_diamond_kinds() -> void:
	_login(_body())
	assert_int(_use_case.handle("diamond")).is_equal(130)
	assert_int(_use_case.handle("paid_diamond")).is_equal(30)


## 前提: ticket の free 2・paid 3、削除行 gone、存在しない ID。操作: item。
## 期待: free + paid = 5。削除行・行なしは 0。
func test_item_is_free_plus_paid() -> void:
	_login(_body())
	assert_int(_use_case.handle("item", "ticket")).is_equal(5)
	assert_int(_use_case.handle("item", "gone")).is_equal(0)
	assert_int(_use_case.handle("item", "none")).is_equal(0)


## 前提: trx_diamond が無い（行なし）・削除行。操作: paid_diamond・diamond。期待: 有償は 0（無償の分だけ diamond に出る）。
func test_missing_or_deleted_diamond_is_zero() -> void:
	_login({"sys_player": {"my_id": "abc"}})
	assert_int(_use_case.handle("paid_diamond")).is_equal(0)
	_login(
		{
			"sys_player": {"my_id": "abc"},
			"trx_diamond": {"platform": "Apple", "paid_amount": 5, "is_delete": true}
		}
	)
	assert_int(_use_case.handle("paid_diamond")).is_equal(0)
	assert_int(_use_case.handle("diamond")).is_equal(0)


## 前提: 未ログイン（保持が空）・知らない種類。操作: handle。期待: 0。
func test_not_logged_in_or_unknown_kind_is_zero() -> void:
	assert_int(_use_case.handle("diamond")).is_equal(0)
	assert_int(_use_case.handle("item", "ticket")).is_equal(0)
	_login(_body())
	assert_int(_use_case.handle("coin")).is_equal(0)

## メールの 5 つの UseCase の単体テスト（偽の Repository。client_design.md 5-3・8-1）。
## 受け取りは open → receive の順、open 失敗で receive に進まない、updated_resources の反映、失敗の分類を確かめる。
extends GdUnitTestSuite

var _api: FakeMailboxRepositories.FakeMailbox
var _items: FakeMailboxRepositories.FakeItems
var _player: LocalPlayerRepository
var _open: OpenMailUseCase
var _receive: ReceiveMailUseCase
var _receive_all: ReceiveAllMailUseCase


func before_test() -> void:
	_api = FakeMailboxRepositories.FakeMailbox.new()
	_items = FakeMailboxRepositories.FakeItems.new()
	_player = LocalPlayerRepository.new()
	var apply := ApplyUpdatedResourcesUseCase.new(_player)
	var builder := MailContentViewBuilder.new(_items)
	_open = OpenMailUseCase.new(_api)
	_receive = ReceiveMailUseCase.new(_api, _open, apply, builder)
	_receive_all = ReceiveAllMailUseCase.new(_api, apply, builder)


func _business(code: int) -> AppError:
	var error := AppError.new(AppError.Kind.BUSINESS)
	error.error_code = code
	return error


## 前提: 一覧の取得が成功・失敗。期待: 条件がそのまま Repository に渡る。失敗は error でそのまま返る。
func test_fetch_list_passes_filter_and_returns_error() -> void:
	var use_case := FetchMailListUseCase.new(_api)
	var filter := MailFilter.new("reward")
	_api.list_result = FetchMailListResult.new(null, MailList.new([], {}, 3))
	var ok := await use_case.handle(filter)
	assert_bool(ok.ok).is_true()
	assert_int(ok.mail_list.total_unread).is_equal(3)
	assert_object(_api.filters[0]).is_same(filter)

	_api.list_result = FetchMailListResult.new(AppError.new(AppError.Kind.NETWORK))
	var failed := await use_case.handle()
	assert_bool(failed.ok).is_false()
	assert_int(failed.error.kind).is_equal(AppError.Kind.NETWORK)
	# 引数なしは条件なし
	assert_dict(_api.filters[1].to_body()).is_empty()


## 前提: open・lock の成功と失敗（20004）。期待: Result がそのまま返り、lock の値と冪等キーが渡る。
func test_open_and_lock() -> void:
	var lock := LockMailUseCase.new(_api)
	assert_bool((await _open.handle(1, "k1")).ok).is_true()
	assert_bool((await lock.handle(1, true, "k2")).ok).is_true()
	assert_array(_api.lock_values).contains_exactly([true])
	assert_array(_api.keys).contains_exactly(["k1", "k2"])

	_api.lock_result = Result.failure(_business(20004))
	var failed := await lock.handle(1, false, "k3")
	assert_bool(failed.ok).is_false()
	assert_int(MailboxError.classify(failed.error)).is_equal(MailboxError.Type.ALREADY_DELETED)


## 前提: 未読のメールの受け取りが成功。期待: open → receive の順。それぞれ別のキーが渡る。
## 所持データ（free_diamond・stamina・通貨）が反映され、表示用の値が数量どおり。
func test_receive_unread_opens_first_and_applies_resources() -> void:
	_player.replace(
		PlayerState.new(
			{"my_id": "a"}, {"trx_item_list": [{"mst_item_id": "free_diamond", "free_amount": 1}]}
		)
	)
	_items.names = {"free_diamond": "無償ダイヤ"}
	var contents: Array[MailContent] = [
		MailContent.new("item", "free_diamond", 100), MailContent.new("stamina", "", 10)
	]
	_api.receive_result = (
		ReceiveMailResult
		. new(
			null,
			contents,
			(
				UpdatedResourcesResponse
				. from_variant(
					{
						"trx_item_list": [{"mst_item_id": "free_diamond", "free_amount": 101}],
						"trx_wallet_list": [{"mst_item_id": "coin", "free_amount": 7}],
						"trx_stamina_list": [{"type": "recovery", "current_stamina": 9}],
					}
				)
			)
		)
	)
	var mail := FakeMailboxRepositories.mail(
		5, true, [FakeMailboxRepositories.content("stamina", "", 10, "スタミナ")]
	)

	var result := await _receive.handle(mail, "open-key", "receive-key")

	assert_bool(result.ok).is_true()
	assert_array(_api.calls).contains_exactly(["open", "receive"])
	assert_array(_api.keys).contains_exactly(["open-key", "receive-key"])
	assert_int(result.failed_step).is_equal(ReceiveMailResult.FailedStep.NONE)
	assert_int(result.views.size()).is_equal(2)
	assert_str(result.views[0].name).is_equal("無償ダイヤ")
	assert_int(result.views[0].amount).is_equal(100)
	# ラベルは受け取る直前のメールの添付から引く
	assert_str(result.views[1].name).is_equal("スタミナ")
	var state := _player.current()
	assert_int(state.trx_list("trx_item_list")[0]["free_amount"]).is_equal(101)
	assert_int(state.trx_list("trx_wallet_list")[0]["free_amount"]).is_equal(7)
	assert_int(state.trx_list("trx_stamina_list")[0]["current_stamina"]).is_equal(9)


## 前提: 既読のメール。期待: open を呼ばず receive だけ。
func test_receive_read_mail_skips_open() -> void:
	var mail := FakeMailboxRepositories.mail(5, false)
	var result := await _receive.handle(mail, "o", "r")
	assert_bool(result.ok).is_true()
	assert_array(_api.calls).contains_exactly(["receive"])
	assert_array(_api.keys).contains_exactly(["r"])


## 前提: open が失敗（通信断）。期待: receive を呼ばず、failed_step = OPEN・失敗の error を返す。反映もしない。
func test_open_failure_stops_before_receive() -> void:
	_api.open_result = Result.failure(AppError.new(AppError.Kind.NETWORK))
	var mail := FakeMailboxRepositories.mail(5, true)
	var result := await _receive.handle(mail, "o", "r")
	assert_bool(result.ok).is_false()
	assert_int(result.failed_step).is_equal(ReceiveMailResult.FailedStep.OPEN)
	assert_int(result.error.kind).is_equal(AppError.Kind.NETWORK)
	assert_array(_api.calls).contains_exactly(["open"])
	assert_bool(_player.current().is_empty()).is_true()


## 前提: receive が 20002 で失敗。期待: failed_step = RECEIVE・分類は ALREADY_RECEIVED。
## updated_resources が付いていても反映しない。
func test_receive_failure_does_not_apply() -> void:
	var failed := ReceiveMailResult.new(
		_business(20002),
		[],
		UpdatedResourcesResponse.from_variant(
			{"trx_item_list": [{"mst_item_id": "x", "free_amount": 1}]}
		)
	)
	_api.receive_result = failed
	var result := await _receive.handle(FakeMailboxRepositories.mail(5, false), "o", "r")
	assert_bool(result.ok).is_false()
	assert_int(result.failed_step).is_equal(ReceiveMailResult.FailedStep.RECEIVE)
	assert_int(MailboxError.classify(result.error)).is_equal(MailboxError.Type.ALREADY_RECEIVED)
	assert_bool(_player.current().is_empty()).is_true()


## 前提: 成功だが updated_resources が空・添付なし。期待: 落ちず、views は空。
func test_receive_with_empty_resources() -> void:
	var result := await _receive.handle(FakeMailboxRepositories.mail(5, false), "o", "r")
	assert_bool(result.ok).is_true()
	assert_int(result.views.size()).is_equal(0)


## 前提: 一括受け取りが成功（カテゴリ指定あり・なし）。期待: category と冪等キーが渡り、所持データが反映され、
## 表示用の値は合算されないまま（メールごと・添付ごと）。ラベルは渡した一覧から引く。
func test_receive_all_success() -> void:
	var contents: Array[MailContent] = [
		MailContent.new("gold", "gold", 5), MailContent.new("gold", "gold", 7)
	]
	_api.receive_all_result = (
		ReceiveAllMailResult
		. new(
			null,
			2,
			contents,
			(
				UpdatedResourcesResponse
				. from_variant(
					{
						"trx_wallet_list": [{"mst_item_id": "coin", "free_amount": 12}],
						"trx_stamina_list": [{"type": "recovery", "current_stamina": 4}],
					}
				)
			)
		)
	)
	var mails: Array[MailItem] = [
		FakeMailboxRepositories.mail(
			1, true, [FakeMailboxRepositories.content("gold", "gold", 5, "ゴールド")]
		)
	]

	# 偽の Repository は同じ結果の実体を返すので、1 回目の確認を済ませてから 2 回目を呼ぶ
	var all := await _receive_all.handle("", "k1", mails)
	assert_bool(all.ok).is_true()
	assert_int(all.total_count).is_equal(2)
	assert_int(all.views.size()).is_equal(2)
	assert_str(all.views[0].name).is_equal("ゴールド")
	var reward := await _receive_all.handle("reward", "k2")
	assert_bool(reward.ok).is_true()
	assert_array(_api.categories).contains_exactly(["", "reward"])
	assert_array(_api.keys).contains_exactly(["k1", "k2"])
	assert_int(_player.current().trx_list("trx_wallet_list")[0]["free_amount"]).is_equal(12)
	assert_int(_player.current().trx_list("trx_stamina_list")[0]["current_stamina"]).is_equal(4)


## 前提: 一括が 20001（受け取るものが無い）。期待: 反映せず error を返す（文は呼び出し側）。
func test_receive_all_not_found() -> void:
	_api.receive_all_result = ReceiveAllMailResult.new(_business(20001))
	var result := await _receive_all.handle("", "k")
	assert_bool(result.ok).is_false()
	assert_int(MailboxError.classify(result.error)).is_equal(MailboxError.Type.NOT_FOUND)
	assert_bool(_player.current().is_empty()).is_true()

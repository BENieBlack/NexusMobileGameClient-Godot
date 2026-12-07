## MailboxActions（書き込みの UseCase 呼び出し・冪等キー・last_action。client_design.md 4-2）の単体テスト。
## UseCase は本物、Repository は偽（渡された冪等キーを記録）。キーは値を出さず「同じか・別か」だけを比べる。
extends GdUnitTestSuite

var _api: FakeMailboxRepositories.FakeMailbox


func _actions() -> MailboxActions:
	_api = FakeMailboxRepositories.FakeMailbox.new()
	var apply := ApplyUpdatedResourcesUseCase.new(LocalPlayerRepository.new())
	var builder := MailContentViewBuilder.new(FakeMailboxRepositories.FakeItems.new())
	var open_mail := OpenMailUseCase.new(_api)
	var actions := MailboxActions.new()
	actions.setup(
		open_mail,
		ReceiveMailUseCase.new(_api, open_mail, apply, builder),
		ReceiveAllMailUseCase.new(_api, apply, builder),
		LockMailUseCase.new(_api)
	)
	return actions


func _error(kind: AppError.Kind, code: int = 0) -> AppError:
	var error := AppError.new(kind)
	error.error_code = code
	return error


## 前提: open が BUSINESS（HTTP 299）で失敗する。期待: 次の open は別のキー（作り直し）。last_action に失敗と error_code。
func test_open_business_error_makes_new_key() -> void:
	var actions := _actions()
	var mail := FakeMailboxRepositories.mail(1)
	_api.open_result = Result.failure(_error(AppError.Kind.BUSINESS, 20002))
	await actions.open(mail)
	await actions.open(mail)
	assert_bool(_api.keys[0] == _api.keys[1]).is_false()
	assert_bool(actions.last_action["ok"]).is_false()
	assert_int(actions.last_action["error_code"]).is_equal(20002)


## 前提: open が通信断で失敗する。期待: 次の open は同じキー（再送で二重処理にならない）。
func test_open_network_error_keeps_key() -> void:
	var actions := _actions()
	var mail := FakeMailboxRepositories.mail(1)
	_api.open_result = Result.failure(_error(AppError.Kind.NETWORK))
	await actions.open(mail)
	await actions.open(mail)
	assert_bool(_api.keys[0] == _api.keys[1]).is_true()


## 前提: 一括受け取りが成功する。期待: キーを捨てる（次は別のキー）。last_action は kind・ok・received を持つ。
func test_receive_all_success_discards_key() -> void:
	var actions := _actions()
	var mails: Array[MailItem] = []
	await actions.receive_all("", mails)
	await actions.receive_all("", mails)
	assert_bool(_api.keys[0] == _api.keys[1]).is_false()
	assert_str(actions.last_action["kind"]).is_equal("receive_all")
	assert_bool(actions.last_action["ok"]).is_true()
	assert_int(actions.last_action["error_code"]).is_equal(-1)


## 前提: 一括受け取りが通信断で失敗する。期待: 同じカテゴリでは同じキー、別のカテゴリでは別のキー（スロットはカテゴリごと）。
func test_receive_all_slots_are_per_category() -> void:
	var actions := _actions()
	var mails: Array[MailItem] = []
	_api.receive_all_result = ReceiveAllMailResult.new(_error(AppError.Kind.NETWORK))
	await actions.receive_all("system", mails)
	await actions.receive_all("system", mails)
	await actions.receive_all("reward", mails)
	assert_bool(_api.keys[0] == _api.keys[1]).is_true()
	assert_bool(_api.keys[1] == _api.keys[2]).is_false()

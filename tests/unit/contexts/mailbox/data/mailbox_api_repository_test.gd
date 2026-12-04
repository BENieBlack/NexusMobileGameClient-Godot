## MailboxApiRepository の単体テスト。偽の通信で、URL・本文・冪等キーの有無・失敗の AppError 化を確かめる
## （login_bonus_calendar_api_repository_test の方式。client_design.md 7-4・8-1）。
## 冪等キーの値は出力に出さず、有無と、渡した値の一致だけを比べる。
extends GdUnitTestSuite

const KEY_HEADER := "X-Unique-Request-Identifier"

var _client: FakeApiClient
var _repository: MailboxApiRepository


func before_test() -> void:
	_client = auto_free(FakeApiClient.new())
	_client.configure(FakeApiClient.FakeAuth.new("tok", "ref"), null)
	_repository = MailboxApiRepository.new(_client)


func _body(call: Dictionary) -> Dictionary:
	return JSON.parse_string(call["body"])


## JSON の数値は float で読まれるので、ID の比較は int に直す。
func _id(body: Dictionary) -> int:
	return int(body["trx_mailbox_id"])


func _key(call: Dictionary) -> String:
	return FakeApiClient.header_value(call["headers"], KEY_HEADER)


## 前提: 200 の list 応答。期待: POST /mailbox/list・冪等キーのヘッダー無し・Authorization あり。応答が MailList になる。
func test_list_has_no_idempotency_key() -> void:
	_client.handler = func(_m, _u, _h, _b):
		return FakeApiClient.response(
			200, {"mailbox_list": [{"trx_mailbox_id": 1}], "unread_counts": [], "total_unread": 0}
		)
	var result := await _repository.fetch_list(MailFilter.new())

	assert_bool(result.ok).is_true()
	assert_int(result.mail_list.mails.size()).is_equal(1)
	var call: Dictionary = _client.calls[0]
	assert_str(call["method"]).is_equal("POST")
	assert_str(call["url"]).ends_with("/mailbox/list")
	assert_str(_key(call)).is_empty()
	assert_str(FakeApiClient.header_value(call["headers"], "Authorization")).is_equal("Bearer tok")


## 前提: 条件なし・全条件・一部だけ。期待: 有効な条件だけが本文に入る（無効はキーごと無い）。条件なしは {}。
func test_list_body_has_only_active_conditions() -> void:
	_client.handler = func(_m, _u, _h, _b): return FakeApiClient.response(200, {})
	await _repository.fetch_list(MailFilter.new())
	await _repository.fetch_list(MailFilter.new("reward", "urgent", true, true))
	await _repository.fetch_list(MailFilter.new("", "", true, false))

	assert_dict(_body(_client.calls[0])).is_empty()
	var all := _body(_client.calls[1])
	assert_str(all["category"]).is_equal("reward")
	assert_str(all["priority"]).is_equal("urgent")
	assert_bool(all["only_unread"]).is_true()
	assert_bool(all["only_locked"]).is_true()
	var partial := _body(_client.calls[2])
	assert_array(partial.keys()).contains_exactly(["only_unread"])


## 前提: open・receive・lock・receive_all を呼ぶ。期待: 4 つとも冪等キーつき（渡した値）で、URL・本文が仕様どおり。
func test_writes_send_key_and_body() -> void:
	_client.handler = func(_m, _u, _h, _b): return FakeApiClient.response(200, {})
	await _repository.open(7, "k-open")
	await _repository.receive(7, "k-receive")
	await _repository.lock(7, true, "k-lock")
	await _repository.receive_all("", "k-all")

	var expected := [
		["/mailbox/open", "k-open"],
		["/mailbox/receive", "k-receive"],
		["/mailbox/lock", "k-lock"],
		["/mailbox/receive_all", "k-all"],
	]
	for i in range(4):
		var call: Dictionary = _client.calls[i]
		assert_str(call["method"]).is_equal("POST")
		assert_str(call["url"]).ends_with(expected[i][0])
		# 値そのものは出力に出さず、一致だけを比べる
		assert_bool(_key(call) == expected[i][1]).is_true()
	assert_int(_id(_body(_client.calls[0]))).is_equal(7)
	assert_int(_id(_body(_client.calls[1]))).is_equal(7)
	var lock_body := _body(_client.calls[2])
	assert_int(_id(lock_body)).is_equal(7)
	assert_bool(lock_body["is_locked"]).is_true()
	var lock_off := await _repository.lock(7, false, "k")
	assert_bool(lock_off.ok).is_true()
	assert_bool(_body(_client.calls[4])["is_locked"]).is_false()


## 前提: receive_all。期待: trx_mailbox_ids は送らない。category は指定時だけ（空はキーごと無い）。
func test_receive_all_body() -> void:
	_client.handler = func(_m, _u, _h, _b): return FakeApiClient.response(200, {})
	await _repository.receive_all("", "k")
	await _repository.receive_all("reward", "k")
	var without := _body(_client.calls[0])
	assert_bool(without.has("trx_mailbox_ids")).is_false()
	assert_bool(without.has("category")).is_false()
	var with_category := _body(_client.calls[1])
	assert_bool(with_category.has("trx_mailbox_ids")).is_false()
	assert_str(with_category["category"]).is_equal("reward")


## 前提: 299（20002）・409・通信断。期待: BUSINESS（error_code つき）・CONFLICT・NETWORK の AppError で返る。
## BUSINESS だけ冪等キーを再利用できない。
func test_failures_become_app_errors() -> void:
	_client.handler = func(_m, _u, _h, _b):
		return FakeApiClient.response(299, {"error_code": 20002, "message": "m"})
	var business := await _repository.receive(1, "k")
	assert_bool(business.ok).is_false()
	assert_int(business.error.kind).is_equal(AppError.Kind.BUSINESS)
	assert_int(business.error.error_code).is_equal(20002)
	assert_bool(IdempotencyKey.can_reuse(business.error.kind)).is_false()

	_client.handler = func(_m, _u, _h, _b):
		return FakeApiClient.response(409, {"error_code": 40900})
	var conflict := await _repository.receive_all("", "k")
	assert_int(conflict.error.kind).is_equal(AppError.Kind.CONFLICT)
	assert_bool(IdempotencyKey.can_reuse(conflict.error.kind)).is_true()

	_client.handler = func(_m, _u, _h, _b): return FakeApiClient.network_error()
	assert_int((await _repository.fetch_list(MailFilter.new())).error.kind).is_equal(
		AppError.Kind.NETWORK
	)
	assert_int((await _repository.open(1, "k")).error.kind).is_equal(AppError.Kind.NETWORK)
	assert_int((await _repository.lock(1, true, "k")).error.kind).is_equal(AppError.Kind.NETWORK)

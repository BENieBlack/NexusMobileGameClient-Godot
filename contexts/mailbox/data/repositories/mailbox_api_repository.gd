## メールボックス API 5 本の呼び出し（MailboxRepository の実装。client_design.md 4-1・4-2）。
##
## 流れ（すべて POST・認証必須。Authorization・401 の refresh は ApiClient が行う）:
##   fetch_list   /mailbox/list        本文は有効な絞り込みだけ（条件なしは {}）。冪等キーなし
##   open         /mailbox/open        本文 trx_mailbox_id。冪等キーあり。成否だけ
##   receive      /mailbox/receive     本文 trx_mailbox_id。冪等キーあり → ReceiveMailResponse
##   receive_all  /mailbox/receive_all trx_mailbox_ids は送らない（N5）。category は指定時だけ。冪等キーあり
##   lock         /mailbox/lock        本文 trx_mailbox_id・is_locked。冪等キーあり。成否だけ
## 失敗は ApiResult.to_app_error() で返す（HTTP 299 の error_code は AppError.error_code に入る）。
class_name MailboxApiRepository
extends MailboxRepository

var _api_client: ApiClient


func _init(api_client: ApiClient) -> void:
	_api_client = api_client


func fetch_list(filter: MailFilter) -> FetchMailListResult:
	# 冪等キーを付けない（options を渡さない）
	var api_result := await _api_client.request("POST", "/mailbox/list", filter.to_body())
	if not api_result.ok:
		return FetchMailListResult.new(api_result.to_app_error())
	return FetchMailListResult.new(null, MailboxListResponse.from_dict(api_result.data).to_domain())


func open(trx_mailbox_id: int, idempotency_key: String) -> Result:
	var api_result := await _api_client.request(
		"POST",
		"/mailbox/open",
		{"trx_mailbox_id": trx_mailbox_id},
		{"idempotency_key": idempotency_key}
	)
	return _to_result(api_result)


func receive(trx_mailbox_id: int, idempotency_key: String) -> ReceiveMailResult:
	var api_result := await _api_client.request(
		"POST",
		"/mailbox/receive",
		{"trx_mailbox_id": trx_mailbox_id},
		{"idempotency_key": idempotency_key}
	)
	if not api_result.ok:
		return ReceiveMailResult.new(api_result.to_app_error())
	return ReceiveMailResponse.from_dict(api_result.data).to_domain()


func receive_all(category: String, idempotency_key: String) -> ReceiveAllMailResult:
	# trx_mailbox_ids は送らない。category は指定時だけ（キーごと送らない）
	var body := {}
	if category != "":
		body["category"] = category
	var api_result := await _api_client.request(
		"POST", "/mailbox/receive_all", body, {"idempotency_key": idempotency_key}
	)
	if not api_result.ok:
		return ReceiveAllMailResult.new(api_result.to_app_error())
	return ReceiveAllMailResponse.from_dict(api_result.data).to_domain()


func lock(trx_mailbox_id: int, is_locked: bool, idempotency_key: String) -> Result:
	var api_result := await _api_client.request(
		"POST",
		"/mailbox/lock",
		{"trx_mailbox_id": trx_mailbox_id, "is_locked": is_locked},
		{"idempotency_key": idempotency_key}
	)
	return _to_result(api_result)


## 応答の中身を使わない API の結果（成否だけ）。
func _to_result(api_result: ApiResult) -> Result:
	if not api_result.ok:
		return Result.failure(api_result.to_app_error())
	return Result.success()

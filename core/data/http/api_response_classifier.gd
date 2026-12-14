## HTTP 応答の分類（client_design.md 3-5。core/data/http）。
##
## 目的: HTTP の結果（status・本文・通信結果）を ApiResult（AppError.Kind）に振り分ける規則を、
##       ApiClient の送受信から切り離して 1 か所に置く。状態なしの純関数（Node・通信に依存しない）で、
##       単体テストは応答の辞書を渡すだけで書ける。
## 使い方: ApiResponseClassifier.classify(response, use_auth, allow_empty_body)。response は
##       ApiClient._send_http の戻り値と同じ辞書 {"result", "status", "headers", "body"}。
class_name ApiResponseClassifier
extends RefCounted

## サーバー独自の業務エラーの HTTP ステータス（api.md。2xx 扱いなので専用に見分ける）
const HTTP_BUSINESS_ERROR := 299

## 503 のうち、メンテナンスではなくロック基盤の不達を表す error_code（サーバー api.md）
const ERROR_CODE_SERVER_BUSY := 50300

## ApiClient._send_http が URL を検査で止めたときの戻り値に付けるキー（値は true）。classify・ApiClient.download が見る
const KEY_TRANSPORT_REJECTED := "transport_rejected"


## HTTP の結果を ApiResult に分類する（client_design.md 3-5 の判定の順）。
## 1. 通信自体の失敗 → NETWORK  2. 401  3. 429  4. 503  5. 409  6. 299  7. 422・その他の非 2xx
## 8. 2xx で本文が JSON(Dictionary) でない → PARSE。401・429・503（メンテ）は error_code を持たない。
static func classify(
	response: Dictionary, use_auth: bool, allow_empty_body: bool = false
) -> ApiResult:
	# 送信前の検査で止めた（通信していない）。端末内の設定の誤りなので LOCAL
	if response.get(KEY_TRANSPORT_REJECTED, false):
		return transport_rejected_result()
	var result_code: int = response.get("result", HTTPRequest.RESULT_CANT_CONNECT)
	if result_code != HTTPRequest.RESULT_SUCCESS:
		return ApiResult.make_error(AppError.Kind.NETWORK)

	var status: int = response.get("status", 0)
	var headers: PackedStringArray = response.get("headers", PackedStringArray())
	var body: PackedByteArray = response.get("body", PackedByteArray())

	# 本文は 1 度だけ読む。読めない・Dictionary でないときは parsed = false（失敗系では空の辞書で続ける）
	var json := JSON.new()
	var text := body.get_string_from_utf8()
	var parsed := json.parse(text) == OK and json.data is Dictionary
	# サーバーは「返す項目が無い」成功（consent など）を `[]` で返す（PHP の空配列は JSON の配列になるため）。
	# 空の配列・空の本文は、呼び出し側が options の allow_empty_body で許したとき、HTTP 2xx（299 を除く）に
	# 限り「空の辞書」として成功扱いにする。既定では許さない: プロキシなどが返した空の 200 を login が
	# 成功と誤認し、player とログインボーナスを空で置き換えてしまうのを防ぐため（consent だけが指定する）。
	# 要素のある配列は許可の有無にかかわらず PARSE。299（業務エラー）は error_code を読むので辞書が必須
	if (
		allow_empty_body
		and not parsed
		and status >= 200
		and status < 300
		and status != HTTP_BUSINESS_ERROR
	):
		if text.strip_edges() == "" or (json.parse(text) == OK and json.data == []):
			parsed = true
	# 空の配列・空本文で成功扱いにした場合も、data は空の辞書になる
	var data: Dictionary = json.data if json.data is Dictionary and parsed else {}
	var server_message := str(data.get("message", ""))

	var result: ApiResult
	if status == 401:
		# 認証付き: トークン期限切れ（refresh の対象）。認証なし: sign_up の署名不正（本文の error で文言を分ける）
		if use_auth:
			result = ApiResult.make_error(AppError.Kind.SESSION_EXPIRED, status, server_message)
		else:
			result = ApiResult.make_error(AppError.Kind.SIGNATURE, status, server_message)
			result.error_name = str(data.get("error", ""))
	elif status == 429:
		result = ApiResult.make_error(AppError.Kind.RATE_LIMITED, status, server_message)
		result.retry_after = int(data.get("retry_after", 0))
	elif status == 503:
		result = _classify_service_unavailable(data, server_message)
	elif status == 409:
		result = ApiResult.make_error(AppError.Kind.CONFLICT, status, server_message)
	elif status == HTTP_BUSINESS_ERROR:
		if not parsed:
			return ApiResult.make_error(AppError.Kind.PARSE, status)
		result = ApiResult.make_error(AppError.Kind.BUSINESS, status, server_message)
		result.error_code = int(data.get("error_code", -1))
	elif status == 422:
		result = ApiResult.make_error(AppError.Kind.VALIDATION, status, server_message)
	elif status < 200 or status >= 300:
		result = ApiResult.make_error(AppError.Kind.SERVER_ERROR, status, server_message)
		if data.has("error_code"):
			result.error_code = int(data["error_code"])
	elif not parsed:
		return ApiResult.make_error(AppError.Kind.PARSE, status)
	else:
		return ApiResult.make_ok(status, data, headers)

	result.data = data
	result.headers = headers
	return result


## 送信前の検査で止めたときの失敗（Kind.LOCAL。文言は TransportPolicy。URL の値は入れない）。
## 具体的な理由コードは ApiClient 側で保持していない（rejected の真偽だけ）ため、
## message_for は理由によらず同じ文言を返す前提で REASON_INSECURE_SCHEME を渡す。
static func transport_rejected_result() -> ApiResult:
	return ApiResult.make_error(
		AppError.Kind.LOCAL, 0, TransportPolicy.message_for(TransportPolicy.REASON_INSECURE_SCHEME)
	)


## 503 を、ロック基盤の不達（error_code = 50300 → SERVER_BUSY）とメンテナンス（error_code 無し）に分ける。
static func _classify_service_unavailable(data: Dictionary, server_message: String) -> ApiResult:
	if data.has("error_code") and int(data["error_code"]) == ERROR_CODE_SERVER_BUSY:
		var busy := ApiResult.make_error(AppError.Kind.SERVER_BUSY, 503, server_message)
		busy.error_code = ERROR_CODE_SERVER_BUSY
		return busy
	var maintenance := ApiResult.make_error(AppError.Kind.MAINTENANCE, 503, server_message)
	maintenance.maintenance = {
		"title": data.get("title", ""),
		"message": data.get("message", ""),
		"start_at": data.get("start_at", null),
		"end_at": data.get("end_at", null),
	}
	return maintenance

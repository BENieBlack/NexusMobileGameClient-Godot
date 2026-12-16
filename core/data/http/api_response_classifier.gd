## HTTP 応答の分類（client_design.md 3-5。core/data/http）。
##
## 目的: HTTP の結果（status・本文・通信結果）を ApiResult（AppError.Kind）に振り分ける規則を、
##       ApiClient の送受信から切り離して 1 か所に置く。状態なしの純関数（Node・通信に依存しない）で、
##       単体テストは応答の辞書を渡すだけで書ける。
## 使い方: ApiResponseClassifier.classify(response, use_auth, allow_empty_body)。response は
##       ApiClient._send_http の戻り値と同じ辞書 {"result", "status", "headers", "body"}。
## 構成: classify() 本体は「通信失敗の判定」「本文のパース呼び出し」「ステータスごとの振り分け呼び出し」
##       だけにする。本文のパース（空本文の成功扱いを含む）は `_parse_body`、各ステータスの判定
##       （401・429・503・409・299・422・その他非 2xx・2xx 成功時のパース判定）は
##       それぞれ `_classify_*` の private な static 関数に分けている（1 関数 1 判定）。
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
	# --- 1. 通信自体の失敗 ---
	# 送信前の検査で止めた（通信していない）。端末内の設定の誤りなので LOCAL
	if response.get(KEY_TRANSPORT_REJECTED, false):
		return transport_rejected_result()
	var result_code: int = response.get("result", HTTPRequest.RESULT_CANT_CONNECT)
	if result_code != HTTPRequest.RESULT_SUCCESS:
		return ApiResult.make_error(AppError.Kind.NETWORK)

	var status: int = response.get("status", 0)
	var headers: PackedStringArray = response.get("headers", PackedStringArray())
	var body: PackedByteArray = response.get("body", PackedByteArray())

	# --- 2. 本文のパース ---
	# 本文は 1 度だけ読む（理由は _parse_body）。失敗系では空の辞書で続ける
	var body_result := _parse_body(body, status, allow_empty_body)
	var parsed := body_result.parsed
	var data := body_result.data
	var server_message := str(data.get("message", ""))

	# --- 3. ステータスごとの振り分け呼び出し ---
	# 299 は error_code を読むため、本文が読めなければここで PARSE として打ち切る（業務エラーの判定の手前）
	if status == HTTP_BUSINESS_ERROR and not parsed:
		return ApiResult.make_error(AppError.Kind.PARSE, status)
	# 299 以外の 2xx は成功系で data・headers を自分で持つため、ここで直接返す
	if status >= 200 and status < 300 and status != HTTP_BUSINESS_ERROR:
		return _classify_success(status, data, headers, parsed)

	var result: ApiResult
	if status == 401:
		result = _classify_unauthorized(status, data, server_message, use_auth)
	elif status == 429:
		result = _classify_rate_limited(status, data, server_message)
	elif status == 503:
		result = _classify_service_unavailable(data, server_message)
	elif status == 409:
		result = _classify_conflict(status, server_message)
	elif status == HTTP_BUSINESS_ERROR:
		result = _classify_business_error(status, data, server_message)
	elif status == 422:
		result = _classify_validation_error(status, server_message)
	else:
		result = _classify_server_error(status, data, server_message)

	result.data = data
	result.headers = headers
	return result


## _parse_body の結果（本文が読めたか・読めた辞書）。読めなかったときの data は空の辞書
class ParsedBody:
	extends RefCounted
	var parsed: bool = false
	var data: Dictionary = {}


## 本文を 1 度だけ読み、JSON の辞書として読めたか（parsed）と、その辞書（data）を返す。
## 読めない・Dictionary でないときは parsed = false・data = 空の辞書。
## allow_empty_body・status による空本文の成功扱いの規則はここに閉じる。
static func _parse_body(body: PackedByteArray, status: int, allow_empty_body: bool) -> ParsedBody:
	var result := ParsedBody.new()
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
	result.parsed = parsed
	if parsed:
		result.data = json.data if json.data is Dictionary else {}
	return result


## 送信前の検査で止めたときの失敗（Kind.LOCAL。文言は TransportPolicy。URL の値は入れない）。
## 具体的な理由コードは ApiClient 側で保持していない（rejected の真偽だけ）ため、
## message_for は理由によらず同じ文言を返す前提で REASON_INSECURE_SCHEME を渡す。
static func transport_rejected_result() -> ApiResult:
	return ApiResult.make_error(
		AppError.Kind.LOCAL, 0, TransportPolicy.message_for(TransportPolicy.REASON_INSECURE_SCHEME)
	)


## 401: 認証付き（use_auth）はトークン期限切れ（refresh の対象）。認証なしは sign_up の署名不正で、
## 本文の error（error_name）で文言を分ける。
static func _classify_unauthorized(
	status: int, data: Dictionary, server_message: String, use_auth: bool
) -> ApiResult:
	if use_auth:
		return ApiResult.make_error(AppError.Kind.SESSION_EXPIRED, status, server_message)
	var result := ApiResult.make_error(AppError.Kind.SIGNATURE, status, server_message)
	result.error_name = str(data.get("error", ""))
	return result


## 429: レート制限。待つ秒数（retry_after）を本文から読む
static func _classify_rate_limited(
	status: int, data: Dictionary, server_message: String
) -> ApiResult:
	var result := ApiResult.make_error(AppError.Kind.RATE_LIMITED, status, server_message)
	result.retry_after = int(data.get("retry_after", 0))
	return result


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


## 409: 競合
static func _classify_conflict(status: int, server_message: String) -> ApiResult:
	return ApiResult.make_error(AppError.Kind.CONFLICT, status, server_message)


## 299: サーバー独自の業務エラー（HTTP は 2xx 扱い）。本文が読めない場合は classify() 側で先に
## PARSE として打ち切るため、ここに来るのは本文（error_code）が読めたときだけ。
static func _classify_business_error(
	status: int, data: Dictionary, server_message: String
) -> ApiResult:
	var result := ApiResult.make_error(AppError.Kind.BUSINESS, status, server_message)
	result.error_code = int(data.get("error_code", -1))
	return result


## 422: 入力検証エラー
static func _classify_validation_error(status: int, server_message: String) -> ApiResult:
	return ApiResult.make_error(AppError.Kind.VALIDATION, status, server_message)


## 401・429・503・409・299・422 のどれでもない非 2xx（5xx の一般形・404 など）。
## error_code を持つ本文があれば ApiResult に乗せる（無い応答もあるため has で確かめる）
static func _classify_server_error(
	status: int, data: Dictionary, server_message: String
) -> ApiResult:
	var result := ApiResult.make_error(AppError.Kind.SERVER_ERROR, status, server_message)
	if data.has("error_code"):
		result.error_code = int(data["error_code"])
	return result


## 299 を除く 2xx の成功判定。本文が JSON(Dictionary) として読めていなければ PARSE、
## 読めていれば ApiResult.make_ok で成功を返す（data・headers はここで持つ）。
static func _classify_success(
	status: int, data: Dictionary, headers: PackedStringArray, parsed: bool
) -> ApiResult:
	if not parsed:
		return ApiResult.make_error(AppError.Kind.PARSE, status)
	return ApiResult.make_ok(status, data, headers)

## Slack の webhook へ投稿する送信部品（client_design 6 節。要件 F13・F18・D-5）。
##
## ApiClient を通さない理由: ApiClient は Authorization・署名・冪等キーを付け、401 で refresh し session_expired を
## 出す。Slack への投稿はどれも要らず、付けると宛先に認証情報を送る事故になる（混ざる経路そのものを持たない）。
## 流れ（post）:
##   1. 同時 1 つ: 送信中なら受け付けない（accepted = false）
##   2. 送る前の検査: WebhookUrl（https・ホスト・形）と TransportPolicy.check(url, false)。debug でも http は通さない。
##      落ちたら通信せず INVALID_CONFIG（値は出さない）
##   3. 送る: ヘッダーは Content-Type: application/json だけ、本文は {"text": …}。認証・署名は付けない
##   4. 結果を PostOutcome.classify（HTTP ステータスだけで分類）。自動再試行はしない（押したときだけ送る）
## 通信は注入する transport（Callable(url, headers: PackedStringArray, body: String, timeout: float) ->
## Dictionary{result, status}）で差し替える。既定は HTTPRequest を 1 回ごとに作って破棄し、リダイレクトは辿らない
## （max_redirects = 0）。録画用の偽の送信（--qa-report-record）は make_fake で、HTTPRequest を作らない。
## ログは成否と失敗の種別を push_warning で 1 行だけ（WARNING 型は ScriptErrorLogger の対象外なので再帰しない。
## URL・応答の本文・投稿の本文は出さない）。
class_name WebhookSender
extends Node

## 偽の送信が返事を返すまでの待ち（秒）。「通知しています…」の表示を録画で見せるため
const FAKE_DELAY_SEC := 0.8

## 送信にだけ付けるヘッダー（これ以外を付けない。F18）
const CONTENT_TYPE_HEADER := "Content-Type: application/json"


## post の結果（Result は共通の型の名前と衝突するので PostResult）。accepted が偽なら送らなかった（送信中）で、outcome・status は意味を持たない。
class PostResult:
	extends RefCounted
	var accepted: bool = false
	var outcome: PostOutcome.Value = PostOutcome.Value.UNREACHABLE
	var status: int = 0


## 通信の実体。引数なしの Callable() なら既定（HTTPRequest）を使う
var transport: Callable = Callable()
## URL の検査を行うか。偽の送信だけ false（webhook が無くても録画できるように。通信しないので安全）
var validate_url: bool = true

var _busy: bool = false


## 録画用の偽の送信を作る。state は --qa-report-record の値（ok・rejected・timeout・rate_limited・unreachable）。
## HTTPRequest を作らず、URL の検査もしない（実際の通信は起きない）。
static func make_fake(state: String) -> WebhookSender:
	var sender := WebhookSender.new()
	sender.validate_url = false
	sender.transport = Callable(sender, "_fake_transport").bind(state)
	return sender


## HTTPRequest に付ける設定（リダイレクトを辿らない・タイムアウト）。テストが設定を確かめられるよう分けてある。
static func configure_request(http: HTTPRequest, timeout: float) -> void:
	http.max_redirects = 0
	http.timeout = timeout


func is_busy() -> bool:
	return _busy


## text を url へ投稿する。await で待つ（画面を固めない）。
func post(url: String, text: String) -> PostResult:
	var result := PostResult.new()
	# --- 1. 同時 1 つ ---
	if _busy:
		return result
	result.accepted = true
	_busy = true
	# --- 2. 送る前の検査（値は出さない） ---
	if validate_url and not _url_allowed(url):
		result.outcome = PostOutcome.Value.INVALID_CONFIG
		_busy = false
		_log(result.outcome)
		return result
	# --- 3. 送る（ヘッダーは Content-Type だけ。本文に webhook の値は入れない） ---
	var headers := PackedStringArray([CONTENT_TYPE_HEADER])
	var body := JSON.stringify({"text": text})
	var send: Callable = transport if transport.is_valid() else Callable(self, "_http_transport")
	var response: Variant = await send.call(url, headers, body, ReportLimits.POST_TIMEOUT_SEC)
	# --- 4. 結果の分類（応答の型が違えば届かなかった扱い） ---
	var result_code := HTTPRequest.RESULT_CANT_CONNECT
	if response is Dictionary:
		result_code = int((response as Dictionary).get("result", HTTPRequest.RESULT_CANT_CONNECT))
		result.status = int((response as Dictionary).get("status", 0))
	result.outcome = PostOutcome.classify(result_code, result.status)
	_busy = false
	_log(result.outcome)
	return result


## 送ってよい URL か。debug ビルドでも http を通さない（TransportPolicy の第 2 引数は常に false）
func _url_allowed(url: String) -> bool:
	if not WebhookUrl.is_valid(url):
		return false
	return TransportPolicy.check(url, false) == TransportPolicy.REASON_NONE


## 既定の通信。1 回ごとに HTTPRequest を作って破棄する（ApiClient._transmit と同じ）。
func _http_transport(
	url: String, headers: PackedStringArray, body: String, timeout: float
) -> Dictionary:
	var http := HTTPRequest.new()
	configure_request(http, timeout)
	add_child(http)
	var error := http.request(url, headers, HTTPClient.METHOD_POST, body)
	if error != OK:
		http.queue_free()
		return {"result": HTTPRequest.RESULT_CANT_CONNECT, "status": 0}
	var response: Array = await http.request_completed
	http.queue_free()
	return {"result": response[0], "status": response[1]}


## 偽の通信（録画用）。状態に応じた (result, status) を、少し待ってから返す。
func _fake_transport(
	_url: String, _headers: PackedStringArray, _body: String, _timeout: float, state: String
) -> Dictionary:
	if is_inside_tree():
		await get_tree().create_timer(FAKE_DELAY_SEC).timeout
	match state:
		"rejected":
			return {"result": HTTPRequest.RESULT_SUCCESS, "status": 500}
		"timeout":
			return {"result": HTTPRequest.RESULT_TIMEOUT, "status": 0}
		"rate_limited":
			return {"result": HTTPRequest.RESULT_SUCCESS, "status": 429}
		"unreachable":
			return {"result": HTTPRequest.RESULT_CANT_CONNECT, "status": 0}
	return {"result": HTTPRequest.RESULT_SUCCESS, "status": 200}


## 成否と失敗の種別だけを 1 行（値は出さない。6-4）
func _log(outcome: PostOutcome.Value) -> void:
	push_warning(log_line(outcome))


## ログ 1 行の文字列。URL・本文は引数に取らないので入らない（テストが直接検査する）
static func log_line(outcome: PostOutcome.Value) -> String:
	return "[QaReport] 投稿の結果: %s" % PostOutcome.log_name(outcome)

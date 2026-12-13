## WebhookSender（client_design 6 節・8-4）の単体テスト。通信は偽の transport で差し替え、実際の通信はしない。
extends GdUnitTestSuite

## 実在しない形のダミー（許可ホストの形だけ満たす）
const URL := "https://hooks.slack.com/services/T0000/B0000/dummy0000"

## 偽の transport が記録した呼び出し [{url, headers, body, timeout}]
var _calls: Array[Dictionary] = []
## 偽の transport が返す値
var _reply: Dictionary = {"result": HTTPRequest.RESULT_SUCCESS, "status": 200}


func _transport(
	url: String, headers: PackedStringArray, body: String, timeout: float
) -> Dictionary:
	_calls.append({"url": url, "headers": headers, "body": body, "timeout": timeout})
	return _reply


func _sender() -> WebhookSender:
	_calls = []
	_reply = {"result": HTTPRequest.RESULT_SUCCESS, "status": 200}
	var sender: WebhookSender = auto_free(WebhookSender.new())
	sender.transport = _transport
	return sender


## 前提: 偽の transport が 200 を返す。操作: post。
## 期待: ヘッダーは Content-Type だけ・本文は {"text": …}・本文に URL が入らない・タイムアウトは ReportLimits の値・OK。
func test_post_sends_only_content_type_and_text() -> void:
	var sender := _sender()
	var result := await sender.post(URL, "テスト本文")
	assert_bool(result.accepted).is_true()
	assert_int(result.outcome).is_equal(PostOutcome.Value.OK)
	assert_int(_calls.size()).is_equal(1)
	var call := _calls[0]
	assert_str(call["url"]).is_equal(URL)
	assert_array(Array(call["headers"])).is_equal([WebhookSender.CONTENT_TYPE_HEADER])
	var parsed: Variant = JSON.parse_string(call["body"])
	assert_dict(parsed).is_equal({"text": "テスト本文"})
	assert_bool(String(call["body"]).contains("hooks.slack.com")).is_false()
	assert_float(call["timeout"]).is_equal(ReportLimits.POST_TIMEOUT_SEC)


## 前提: transport が各種の (result, status) を返す。操作: post。期待: 6-3 の分類（PostOutcome）と status が返る。
func test_post_classifies_replies() -> void:
	var cases := [
		[HTTPRequest.RESULT_SUCCESS, 500, PostOutcome.Value.REJECTED],
		[HTTPRequest.RESULT_SUCCESS, 429, PostOutcome.Value.RATE_LIMITED],
		[HTTPRequest.RESULT_SUCCESS, 302, PostOutcome.Value.REDIRECTED],
		[HTTPRequest.RESULT_TIMEOUT, 0, PostOutcome.Value.TIMEOUT],
		[HTTPRequest.RESULT_CANT_CONNECT, 0, PostOutcome.Value.UNREACHABLE],
	]
	for c in cases:
		var sender := _sender()
		_reply = {"result": c[0], "status": c[1]}
		var result := await sender.post(URL, "x")
		assert_int(result.outcome).is_equal(c[2])
		assert_int(result.status).is_equal(c[1])
		# 自動再試行はしない: 失敗しても送るのは 1 回だけ
		assert_int(_calls.size()).is_equal(1)


## 前提: transport が result・status を持たない空の応答を返す（壊れた応答）。期待: 届かなかった扱い（UNREACHABLE）で止まらない。
func test_post_with_broken_reply_is_unreachable() -> void:
	var sender := _sender()
	_reply = {}
	var result := await sender.post(URL, "x")
	assert_int(result.outcome).is_equal(PostOutcome.Value.UNREACHABLE)


## 前提: 検査に通らない URL（http・許可外ホスト・空）。操作: post。
## 期待: transport を呼ばず（通信しない）INVALID_CONFIG。debug ビルドでも http を通さない。
func test_invalid_url_is_not_sent() -> void:
	for url in ["", "http://hooks.slack.com/services/a/b/c", "https://example.com/services/a/b/c"]:
		var sender := _sender()
		var result := await sender.post(url, "x")
		assert_int(result.outcome).is_equal(PostOutcome.Value.INVALID_CONFIG)
		assert_int(_calls.size()).is_equal(0)
		assert_bool(sender.is_busy()).is_false()


## 前提: 1 回目の送信が終わっていない間に 2 回目を呼ぶ。期待: 2 回目は受け付けない（accepted = false）。
## 終わったあとは、また送れる。
func test_only_one_post_at_a_time() -> void:
	var sender := _sender()
	var first := PostHolder.new()
	sender.transport = func(_u: String, _h: PackedStringArray, _b: String, _t: float) -> Dictionary:
		# 1 フレーム待つ間に 2 回目を呼ばせる
		await get_tree().process_frame
		return {"result": HTTPRequest.RESULT_SUCCESS, "status": 200}
	_start_post(sender, first)
	assert_bool(sender.is_busy()).is_true()
	var second := await sender.post(URL, "2")
	assert_bool(second.accepted).is_false()
	await await_millis(100)
	assert_bool(first.done).is_true()
	assert_bool(sender.is_busy()).is_false()


class PostHolder:
	extends RefCounted
	var done: bool = false


func _start_post(sender: WebhookSender, holder: PostHolder) -> void:
	await sender.post(URL, "1")
	holder.done = true


## 前提: HTTPRequest に設定を付ける関数。期待: リダイレクトを辿らない（max_redirects = 0）・タイムアウトが入る。
func test_request_configuration() -> void:
	var http: HTTPRequest = auto_free(HTTPRequest.new())
	WebhookSender.configure_request(http, 7.0)
	assert_int(http.max_redirects).is_equal(0)
	assert_float(http.timeout).is_equal(7.0)


## 前提: 録画用の偽の送信（5 つの状態）。操作: post（webhook は空でも通る）。
## 期待: 状態に応じた結果で、HTTPRequest の子を作らない（実際の通信をしない。F20）。
func test_fake_sender_never_creates_http_request() -> void:
	var expected := {
		"ok": PostOutcome.Value.OK,
		"rejected": PostOutcome.Value.REJECTED,
		"timeout": PostOutcome.Value.TIMEOUT,
		"rate_limited": PostOutcome.Value.RATE_LIMITED,
		"unreachable": PostOutcome.Value.UNREACHABLE,
	}
	for state in expected:
		var sender: WebhookSender = auto_free(WebhookSender.make_fake(state))
		add_child(sender)
		var result := await sender.post("", "x")
		assert_int(result.outcome).is_equal(expected[state])
		for child in sender.get_children():
			assert_bool(child is HTTPRequest).is_false()


## 前提: 全ての結果。期待: push_warning の 1 行（log_line）に webhook の URL・ホスト・本文が入らず、結果の名前だけ。
func test_log_line_never_contains_url() -> void:
	for outcome in PostOutcome.Value.values():
		var line := WebhookSender.log_line(outcome)
		assert_bool(line.contains("hooks.slack.com") or line.contains("services/")).is_false()
		assert_bool(line.contains(URL)).is_false()
		assert_str(line).contains(PostOutcome.log_name(outcome))

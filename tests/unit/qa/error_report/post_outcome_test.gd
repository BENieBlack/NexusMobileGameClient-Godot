## PostOutcome（投稿結果の分類。client_design 6-3）の単体テスト。通信なしで (result, status) を直接与える。
extends GdUnitTestSuite


## 前提: (result, status) の全分岐（6-3 の表の各行）。操作: classify。期待: 表どおりの結果。
func test_classify_every_branch() -> void:
	var ok := HTTPRequest.RESULT_SUCCESS
	var cases := [
		# [result, status, 期待]
		[ok, 200, PostOutcome.Value.OK],
		[ok, 204, PostOutcome.Value.OK],
		[ok, 299, PostOutcome.Value.OK],
		[HTTPRequest.RESULT_TIMEOUT, 0, PostOutcome.Value.TIMEOUT],
		[HTTPRequest.RESULT_CANT_CONNECT, 0, PostOutcome.Value.UNREACHABLE],
		[HTTPRequest.RESULT_CANT_RESOLVE, 0, PostOutcome.Value.UNREACHABLE],
		[HTTPRequest.RESULT_CONNECTION_ERROR, 0, PostOutcome.Value.UNREACHABLE],
		[HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR, 0, PostOutcome.Value.UNREACHABLE],
		[HTTPRequest.RESULT_REDIRECT_LIMIT_REACHED, 302, PostOutcome.Value.REDIRECTED],
		[HTTPRequest.RESULT_REDIRECT_LIMIT_REACHED, 0, PostOutcome.Value.REDIRECTED],
		[ok, 301, PostOutcome.Value.REDIRECTED],
		[ok, 302, PostOutcome.Value.REDIRECTED],
		[ok, 399, PostOutcome.Value.REDIRECTED],
		[ok, 429, PostOutcome.Value.RATE_LIMITED],
		[ok, 400, PostOutcome.Value.REJECTED],
		[ok, 404, PostOutcome.Value.REJECTED],
		[ok, 500, PostOutcome.Value.REJECTED],
		[ok, 503, PostOutcome.Value.REJECTED],
		# その他: 1xx・0・範囲外のステータス、未知の結果コード
		[ok, 100, PostOutcome.Value.UNREACHABLE],
		[ok, 0, PostOutcome.Value.UNREACHABLE],
		[ok, 600, PostOutcome.Value.UNREACHABLE],
		[HTTPRequest.RESULT_NO_RESPONSE, 0, PostOutcome.Value.UNREACHABLE],
		[HTTPRequest.RESULT_REQUEST_FAILED, 0, PostOutcome.Value.UNREACHABLE],
	]
	for item in cases:
		(
			assert_int(PostOutcome.classify(item[0], item[1]))
			. override_failure_message("result=%d status=%d" % [item[0], item[1]])
			. is_equal(item[2])
		)


## 前提: 全ての結果。操作: 状態ラベルの文と、ログ用の名前を引く。
## 期待: 文は空でなく、HTTP の番号以外の値（URL など）を含まない。REJECTED だけ番号を含む。ログ名は小文字の固定名。
func test_messages_and_log_names() -> void:
	for outcome in PostOutcome.Value.values():
		var text := PostOutcome.message_of(outcome, 503)
		assert_str(text).is_not_empty()
		assert_bool(text.contains("http")).is_false()
		assert_bool(text.contains("503")).is_equal(outcome == PostOutcome.Value.REJECTED)
		var log_name := PostOutcome.log_name(outcome)
		assert_str(log_name).is_equal(log_name.to_lower())
		assert_str(log_name).is_not_empty()
	assert_str(PostOutcome.message_of(PostOutcome.Value.OK)).is_equal(QaReportText.POST_OK)

## WebhookUrl（webhook の URL の検査。client_design 6-2）と ReportWebhookSource（値の解決。7-1）の単体テスト。
## URL はすべて実在しない形のダミー（秘密の値は使わない）。
extends GdUnitTestSuite

const GOOD := "https://hooks.slack.com/services/T0000/B0000/dummy0000"


## 前提: 許可の形（https・許可ホスト・/services/ の下）。操作: check。期待: OK。
func test_valid_url_passes() -> void:
	assert_int(WebhookUrl.check(GOOD)).is_equal(WebhookUrl.Reason.OK)
	assert_bool(WebhookUrl.is_valid(GOOD)).is_true()
	# ホストの大文字小文字は区別しない（DNS 名の扱い）
	assert_bool(WebhookUrl.is_valid("https://HOOKS.slack.com/services/a")).is_true()


## 前提: 空の値。期待: EMPTY（未設定と同じ扱い）。
func test_empty_is_rejected() -> void:
	assert_int(WebhookUrl.check("")).is_equal(WebhookUrl.Reason.EMPTY)


## 前提: https 以外（http・ws・スキームなし）。期待: NOT_HTTPS。debug ビルドでも通さない（例外なし）。
func test_non_https_is_rejected() -> void:
	for url in [
		"http://hooks.slack.com/services/a",
		"ws://hooks.slack.com/services/a",
		"hooks.slack.com/services/a"
	]:
		assert_int(WebhookUrl.check(url)).is_equal(WebhookUrl.Reason.NOT_HTTPS)


## 前提: 許可外のホスト・サブドメイン・末尾のドット・前方一致で紛らわしいホスト。
## 期待: HOST_NOT_ALLOWED（完全一致。ワイルドカードを使わない）。
func test_host_must_match_exactly() -> void:
	for url in [
		"https://example.invalid/services/a",
		"https://evil.hooks.slack.com/services/a",
		"https://hooks.slack.com.example.invalid/services/a",
		"https://hooks.slack.com./services/a",
	]:
		assert_int(WebhookUrl.check(url)).override_failure_message(url).is_equal(
			WebhookUrl.Reason.HOST_NOT_ALLOWED
		)


## 前提: ユーザー情報（user@・user:pw@）を持つ。期待: HAS_USERINFO（許可ホストを装う形を防ぐ）。
func test_userinfo_is_rejected() -> void:
	for url in [
		"https://user@hooks.slack.com/services/a",  # private-info:allow
		"https://user:pw@hooks.slack.com/services/a",  # private-info:allow
		"https://hooks.slack.com@example.invalid/services/a",  # private-info:allow
	]:
		assert_int(WebhookUrl.check(url)).override_failure_message(url).is_equal(
			WebhookUrl.Reason.HAS_USERINFO
		)


## 前提: ポート指定あり。期待: HAS_PORT。
func test_port_is_rejected() -> void:
	assert_int(WebhookUrl.check("https://hooks.slack.com:443/services/a")).is_equal(
		WebhookUrl.Reason.HAS_PORT
	)


## 前提: フラグメントあり。期待: HAS_FRAGMENT。
func test_fragment_is_rejected() -> void:
	assert_int(WebhookUrl.check(GOOD + "#x")).is_equal(WebhookUrl.Reason.HAS_FRAGMENT)


## 前提: パスが /services/ で始まらない・接頭辞だけ・パスなし。期待: BAD_PATH。
func test_path_must_start_with_services() -> void:
	for url in [
		"https://hooks.slack.com/",
		"https://hooks.slack.com",
		"https://hooks.slack.com/other/a",
		"https://hooks.slack.com/services/",
	]:
		assert_int(WebhookUrl.check(url)).override_failure_message(url).is_equal(
			WebhookUrl.Reason.BAD_PATH
		)


## 前提: 空白・改行・制御文字を含む値（ヘッダーや本文を壊す・別の値が紛れる）。期待: MALFORMED。
func test_whitespace_and_control_chars_are_rejected() -> void:
	for url in [GOOD + " ", " " + GOOD, GOOD + "\n", "https://hooks.slack.com/services/a\tb"]:
		assert_int(WebhookUrl.check(url)).is_equal(WebhookUrl.Reason.MALFORMED)


## 前提: 全ての理由。操作: reason_code。期待: URL の値を含まない、空でない固定の名前。
func test_reason_codes_never_contain_the_url() -> void:
	for reason in WebhookUrl.Reason.values():
		var code := WebhookUrl.reason_code(reason)
		assert_str(code).is_not_empty()
		assert_bool(code.contains("slack") or code.contains("/")).is_false()


# --- ReportWebhookSource ---


## 前提: 埋め込み値あり・環境変数もあり。操作: resolve。期待: 埋め込み値（allow_env に依らない）。
func test_embedded_value_wins() -> void:
	assert_str(ReportWebhookSource.resolve("embedded", "env", true)).is_equal("embedded")
	assert_str(ReportWebhookSource.resolve("embedded", "env", false)).is_equal("embedded")


## 前提: 埋め込み値が空。操作: resolve。期待: allow_env（debug ビルド）が真のときだけ環境変数。
## release のビルドは環境変数を読まない（7-1）。
func test_env_value_is_used_only_when_allowed() -> void:
	assert_str(ReportWebhookSource.resolve("", "env", true)).is_equal("env")
	assert_str(ReportWebhookSource.resolve("", "env", false)).is_empty()


## 前提: どちらも空。期待: ""。値は加工しない（前後の空白もそのまま）。
func test_empty_and_untrimmed() -> void:
	assert_str(ReportWebhookSource.resolve("", "", true)).is_empty()
	assert_str(ReportWebhookSource.resolve("", " v ", true)).is_equal(" v ")


## 前提: git に入れる版のスタブ。期待: webhook・ビルド情報とも空（値を書いてコミットしていない）。
## 値を書くとこのテストが落ちる。QA の複製を作るツールだけが、複製の中を書き換える。
func test_committed_stubs_are_empty() -> void:
	assert_str(EmbeddedReportWebhook.VALUE).is_empty()
	assert_str(QaBuildInfo.KIND).is_empty()
	assert_str(QaBuildInfo.COMMIT).is_empty()
	assert_str(QaBuildInfo.BUILT_AT).is_empty()


## 前提: 埋め込み値あり/なし × 環境変数あり/なし × allow_env 真/偽の全 8 通り。
## 期待: 埋め込みが空でなければ常にそれ。空なら allow_env が真のときだけ環境変数、偽なら環境変数を読まず ""
## （release のビルドが環境変数に左右されない。7-1）。
func test_resolve_all_eight_combinations() -> void:
	for embedded in ["", "EMB"]:
		for env_value in ["", "ENV"]:
			for allow_env in [false, true]:
				var expected := ""
				if embedded != "":
					expected = embedded
				elif allow_env:
					expected = env_value
				var label := "embedded=%s env=%s allow_env=%s" % [embedded, env_value, allow_env]
				(
					assert_str(ReportWebhookSource.resolve(embedded, env_value, allow_env))
					. override_failure_message(label)
					. is_equal(expected)
				)

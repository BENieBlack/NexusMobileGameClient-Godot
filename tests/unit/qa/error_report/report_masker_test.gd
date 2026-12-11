## ReportMasker（マスクの規則 M1〜M11。client_design 5-2）の単体テスト。
## 値はすべて実在しない形のダミー（example.test・example.invalid は予約ドメイン）。
## 規則ごとに「含む入力 → 含まない出力」と、全フィールドにマスクが通ること（反射で網羅）を確かめる。
extends GdUnitTestSuite

const SECRET := "SECRET-xyz"
const EMAIL := "user@example.test"  # private-info:allow


func _mask(text: String, secrets: Array[String] = [], player_id: String = "") -> String:
	return ReportMasker.mask_text(text, PackedStringArray(secrets), player_id)


# --- M1: 既知の秘密値の完全一致 ---


## 前提: 現在のトークンなど（既知の秘密）が本文の複数箇所にある。操作: mask_text。
## 期待: どこにあっても *** になる。空文字の秘密は無視する（全文を壊さない）。
func test_m1_known_secrets_are_replaced_everywhere() -> void:
	assert_str(_mask("a SECRET-xyz b token=SECRET-xyz c", [SECRET, "", "other"])).is_equal(
		"a *** b token=*** c"
	)
	assert_str(_mask("no secret here", [""])).is_equal("no secret here")


# --- M2: プレイヤー ID ---


## 前提: 長さ 10 以上の ID。操作: 文中の ID を伏せる。期待: 先頭 2 + *** + 末尾 2。文中の同じ ID も同じ形。
func test_m2_long_player_id_keeps_head_and_tail() -> void:
	assert_str(ReportMasker.mask_player_id("1234567890123")).is_equal("12***23")
	assert_str(_mask("player 1234567890123 and 1234567890123", [], "1234567890123")).is_equal(
		"player 12***23 and 12***23"
	)


## 前提: 10 文字未満の ID（復元できる長さ）。期待: 全て ***（先頭・末尾も残さない）。
func test_m2_short_player_id_is_fully_hidden() -> void:
	assert_str(ReportMasker.mask_player_id("123456789")).is_equal("***")
	assert_str(ReportMasker.mask_player_id("5")).is_equal("***")
	assert_str(ReportMasker.mask_player_id("")).is_empty()


## 前提: ID が 5。本文に「500」「ID 5」「x5」がある。期待: 単独の 5 だけ伏せ、500 や x5 は壊さない
## （前後が英数字の出現は別物。http_status の 500 を壊さないための回帰）。
func test_m2_does_not_break_longer_tokens() -> void:
	assert_str(_mask("status 500 id 5 x5 5x", [], "5")).is_equal("status 500 id *** x5 5x")


# --- M3・M4・M5 ---


## 前提: Bearer の値・Authorization ヘッダー。期待: `Bearer ***` になり、値が残らない。
func test_m3_bearer() -> void:
	assert_str(_mask("Bearer abc.def-123")).is_equal("Bearer ***")
	var out := _mask("Authorization: Bearer abc.def-123")
	assert_bool(out.contains("abc")).is_false()


## 前提: JWT の形（eyJ で始まる 3 区切り）。期待: [jwt]。
func test_m4_jwt() -> void:
	assert_str(_mask("t=eyJhbGciOi.eyJzdWIiOi.sig_-9 end")).is_equal("t=[jwt] end")


## 前提: キー名にトークンなどを含む `キー=値`・JSON の `"キー": "値"`（大文字小文字は区別しない）。
## 期待: 値が *** になり、キー名は残る。トークン以外のキーは変わらない。
func test_m5_key_value_pairs() -> void:
	assert_str(_mask("device_id=abc other=ok")).is_equal("device_id=*** other=ok")
	# & は最後の M11 で &amp; になる（キー=値の値の区切りとして M5 が先に働く）
	assert_str(_mask("Access_Token=abc&x=1")).is_equal("Access_Token=***&amp;x=1")
	assert_str(_mask('password="p w" y')).is_equal("password=*** y")
	assert_str(_mask('{"nonce": 123, "a": 1}')).is_equal('{"nonce": "***", "a": 1}')
	assert_str(_mask('{"refresh_token": "abc"}')).is_equal('{"refresh_token": "***"}')
	assert_str(_mask("X-Client-Signature=abc")).is_equal("X-Client-Signature=***")
	assert_str(_mask("api_key=k1 app_key=k2 secret=s authorization=a signature=g")).is_equal(
		"api_key=*** app_key=*** secret=*** authorization=*** signature=***"
	)


## 前提: ヘッダー行の形（Authorization・X-Client-*）。期待: 値が *** になる。
## パスの authorization.gd:12 のような行は変えない（誤検出の回帰）。
func test_m5_header_lines_and_no_false_positive_on_paths() -> void:
	assert_str(_mask("Authorization: Basic abcdef")).is_equal("Authorization: ***")
	assert_str(_mask("X-Client-Nonce: n0nce")).is_equal("X-Client-Nonce: ***")
	var path := "at res://contexts/auth/token_store.gd:12 and res://core/authorization.gd:7"
	assert_str(_mask(path)).is_equal(path)


# --- M6・M7 ---


## 前提: メールに見える文字列。期待: [email]。
func test_m6_email() -> void:
	assert_str(_mask("contact " + EMAIL + " now")).is_equal("contact [email] now")


## 前提: UUID（8-4-4-4-12。大文字小文字どちらも）。期待: [uuid]。
func test_m7_uuid() -> void:
	(
		assert_str(
			_mask("id 123e4567-e89b-12d3-a456-426614174000 / 123E4567-E89B-12D3-A456-426614174000")
		)
		. is_equal("id [uuid] / [uuid]")
	)


# --- M8: URL ---


## 前提: パスに数字の区間・クエリのある URL（設計の例）。期待: 数字の区間は :id、クエリは ?***。
func test_m8_url_path_and_query() -> void:
	assert_str(_mask("https://api.example.test/mailbox/12/x?token=ab")).is_equal(
		"https://api.example.test/mailbox/:id/x?***"
	)
	# 20 文字以上の英数字の区間も :id。短い英字の区間は残す
	assert_str(_mask("https://api.example.test/a/abcdefghij0123456789xyz/b")).is_equal(
		"https://api.example.test/a/:id/b"
	)


## 前提: ユーザー情報つきの URL（ドットのないホスト。M6 のメール判定に当たらない形）。
## 期待: ユーザー情報（user:pw@）が消える。フラグメントは残す。文末の句読点は URL に含めない。
func test_m8_userinfo_and_trailing_punctuation() -> void:
	assert_str(_mask("see https://user:pw@localhost/x#frag.")).is_equal(
		"see https://localhost/x#frag."
	)
	assert_str(_mask("(https://api.example.test/a/7), next")).is_equal(
		"(https://api.example.test/a/:id), next"
	)


## 前提: Slack の webhook の URL の形（ダミー）。期待: 全体が [webhook]（M1 の保険。値を知らなくても伏せる）。
func test_m8_webhook_url_is_replaced_as_a_whole() -> void:
	assert_str(_mask("post https://hooks.slack.com/services/T0/B0/dummy ok")).is_equal(
		"post [webhook] ok"
	)
	assert_str(_mask("hooks.slack.com/services/T0/B0/dummy")).is_equal("[webhook]")


## 前提: res:// と user:// のパス。期待: 変えない（M8 の対象外）。
func test_m8_keeps_resource_paths() -> void:
	var text := "res://contexts/mailbox/12/x.gd user://save/12345/a.dat"
	assert_str(_mask(text)).is_equal(text)


# --- M9: 端末の絶対パス ---


## 前提: macOS・Linux のホーム配下・Windows のユーザーフォルダ・アプリの保存先などのパス。
## 期待: ユーザー名の区間だけ *** / その他は [path]。res:// は変えない。
func test_m9_device_paths() -> void:
	var mac := "at /Users/alice/proj/x.gd:3"  # private-info:allow
	assert_str(_mask(mac)).is_equal("at /Users/***/proj/x.gd:3")
	assert_str(_mask("at /home/bob/x.gd")).is_equal("at /home/***/x.gd")  # private-info:allow
	assert_str(_mask("C:\\Users\\carol\\AppData\\x.gd")).is_equal("C:\\Users\\***\\AppData\\x.gd")
	assert_str(_mask("open /private/var/mobile/Containers/abc/x")).is_equal("open [path]")
	assert_str(_mask("open /data/user/0/com.example.app/files/x")).is_equal("open [path]")
	assert_str(_mask("/storage/emulated/0/x and /sdcard/y")).is_equal("[path] and [path]")
	assert_str(_mask("res://data/foo.gd res://home/bar.gd")).is_equal(
		"res://data/foo.gd res://home/bar.gd"
	)


# --- M10: 長い秘密らしい連なり ---


## 前提: 数字と英字が混ざる 32 文字以上の連なり（前後が空白・=・行頭行末）。期待: [secret]。
func test_m10_long_mixed_run_is_replaced() -> void:
	var run := "a1b2c3d4e5f6a1b2c3d4e5f6a1b2c3d4e5f6a1b2"
	assert_str(_mask("v " + run + " end")).is_equal("v [secret] end")
	assert_str(_mask(run)).is_equal("[secret]")
	# 64 桁の 16 進
	assert_str(_mask("h=" + "0123456789abcdef".repeat(4))).is_equal("h=[secret]")


## 前提: 誤検出の回帰。res:// のパス（長い区間・数字入り）・スタックの行・endpoint・ファイル名・
## 数字だけ・英字だけの長い連なり・短い連なり。期待: どれも変わらない。
func test_m10_does_not_touch_paths_stacks_or_plain_runs() -> void:
	var samples := [
		"res://contexts/very/very_long_name_with_digits_0123456789.gd",
		"[1] func foo (res://contexts/mailbox/presentation/mailbox/mailbox_presenter.gd:12)",
		"POST /mailbox/receive",
		"very_long_file_name_with_digits_0123456789_and_more.gd",
		"0123456789012345678901234567890123456789",
		"abcdefghijklmnopqrstuvwxyzabcdefghijklmn",
		"short1234",
	]
	for sample in samples:
		assert_str(_mask(sample)).override_failure_message(sample).is_equal(sample)


## 前提: 秘密でないハッシュの印がある項目（X-Master-Hash）。操作: skip_long_run で通す。
## 期待: M10 だけ免除（連なりが残る）。M1 は通る（既知の秘密は伏せる）。
func test_m10_exemption_keeps_hash_but_not_other_rules() -> void:
	var hash_value := "0123456789abcdef".repeat(4)
	assert_str(ReportMasker.mask_text(hash_value, PackedStringArray(), "", true)).is_equal(
		hash_value
	)
	(
		assert_str(ReportMasker.mask_text(hash_value, PackedStringArray([hash_value]), "", true))
		. is_equal("***")
	)


# --- M11: Slack の書式の無害化 ---


## 前提: メンション・& ・コードブロックの区切り。期待: &amp; &lt; &gt; にし、``` は ''' にする。
func test_m11_slack_escape() -> void:
	assert_str(_mask("<!channel> <@U123> a&b")).is_equal("&lt;!channel&gt; &lt;@U123&gt; a&amp;b")
	assert_str(_mask("x ``` y")).is_equal("x ''' y")


## 前提: M1〜M10 の置換文字列（[jwt] [secret] [email] [uuid] [path] [webhook]）を作る入力。
## 期待: M11 を通っても、置換文字列は &lt; などに変わらない（山括弧を使わないため）。
func test_m11_keeps_replacement_markers() -> void:
	var out := _mask(
		"eyJaaa.eyJbbb.ccc " + EMAIL + " 123e4567-e89b-12d3-a456-426614174000 /private/x"
	)
	assert_str(out).is_equal("[jwt] [email] [uuid] [path]")
	assert_bool(out.contains("&lt;")).is_false()

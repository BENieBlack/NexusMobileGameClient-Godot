## ReverbProtocol の単体テスト（状態なしの純関数。Pusher メッセージの解析と組み立て）。
extends GdUnitTestSuite


func _body(text: String) -> PackedByteArray:
	return text.to_utf8_buffer()


## 前提: 正常な JSON・壊れた JSON・配列・空。期待: 辞書だけ返り、他は null。
func test_parse_message() -> void:
	var ping: Variant = ReverbProtocol.parse_message('{"event":"pusher:ping"}')
	assert_that(ping).is_equal({"event": "pusher:ping"})
	assert_that(ReverbProtocol.parse_message("{broken")).is_null()
	assert_that(ReverbProtocol.parse_message("[1,2]")).is_null()
	assert_that(ReverbProtocol.parse_message("")).is_null()


## 前提: event あり・なし。期待: 名前、無ければ空文字。
func test_event_of() -> void:
	assert_that(ReverbProtocol.event_of({"event": "x"})).is_equal("x")
	assert_that(ReverbProtocol.event_of({})).is_equal("")


## 前提: 扱うイベント 5 つと、未知・空。期待: 扱うものだけ真。
func test_is_known_event() -> void:
	for event: String in ReverbProtocol.KNOWN_EVENTS:
		assert_bool(ReverbProtocol.is_known_event(event)).is_true()
	assert_int(ReverbProtocol.KNOWN_EVENTS.size()).is_equal(5)
	assert_bool(ReverbProtocol.is_known_event("other")).is_false()
	assert_bool(ReverbProtocol.is_known_event("")).is_false()


## 前提: data が JSON 文字列。期待: 辞書に二重デコードされる。
func test_decode_data_string() -> void:
	var msg := {"data": '{"socket_id":"1.2"}'}
	assert_that(ReverbProtocol.decode_data(msg)).is_equal({"socket_id": "1.2"})


## 前提: data が辞書。期待: そのまま。
func test_decode_data_dictionary() -> void:
	assert_that(ReverbProtocol.decode_data({"data": {"title": "t"}})).is_equal({"title": "t"})


## 前提: 不正な JSON 文字列・JSON だが辞書でない・欠落・他の型。期待: 例外なしで空の辞書。
func test_decode_data_invalid() -> void:
	assert_that(ReverbProtocol.decode_data({"data": "{broken"})).is_equal({})
	assert_that(ReverbProtocol.decode_data({"data": "[1]"})).is_equal({})
	assert_that(ReverbProtocol.decode_data({"data": "null"})).is_equal({})
	assert_that(ReverbProtocol.decode_data({})).is_equal({})
	assert_that(ReverbProtocol.decode_data({"data": 5})).is_equal({})


## 前提: キーが揃う・欠落・type が数値。期待: 既定の title、body 空、type は文字列。
func test_notification_fields() -> void:
	var full := ReverbProtocol.notification_fields(
		{"title": "T", "body": "B", "type": "mail"}, "通知"
	)
	assert_that(full).is_equal({"title": "T", "body": "B", "type": "mail"})
	var empty := ReverbProtocol.notification_fields({}, "ギルド通知")
	assert_that(empty).is_equal({"title": "ギルド通知", "body": "", "type": ""})
	assert_str(ReverbProtocol.notification_fields({"type": 3}, "x")["type"]).is_equal("3")


## 前提: auth を含む正常な応答。期待: error なしで auth が返る。
func test_parse_auth_response_ok() -> void:
	var res := ReverbProtocol.parse_auth_response(_body('{"auth":"key:sig"}'))
	assert_str(res["error"]).is_equal(ReverbProtocol.AUTH_ERROR_NONE)
	assert_that(res["auth"]).is_equal("key:sig")


## 前提: 壊れた JSON・配列・空本文。期待: parse エラー。
func test_parse_auth_response_parse_error() -> void:
	for text in ["{broken", "[1]", ""]:
		var res := ReverbProtocol.parse_auth_response(_body(text))
		assert_str(res["error"]).is_equal(ReverbProtocol.AUTH_ERROR_PARSE)


## 前提: auth が欠落・空文字。期待: empty エラー。
func test_parse_auth_response_empty_auth() -> void:
	for text in ["{}", '{"auth":""}']:
		var res := ReverbProtocol.parse_auth_response(_body(text))
		assert_str(res["error"]).is_equal(ReverbProtocol.AUTH_ERROR_EMPTY)


## 前提: user_id・guild_id。期待: チャンネル名の形。
func test_channel_names() -> void:
	assert_str(ReverbProtocol.personal_channel("42")).is_equal("private-notification.42")
	assert_str(ReverbProtocol.guild_channel(7)).is_equal("presence-guild.7")


## 前提: トークン。期待: ヘッダー 3 つ（元の _build_auth_request と同じ順・文言）。
func test_auth_headers() -> void:
	assert_array(ReverbProtocol.auth_headers("tok")).is_equal(
		PackedStringArray(
			[
				"Content-Type: application/json",
				"Accept: application/json",
				"Authorization: Bearer tok"
			]
		)
	)


## 前提: 切り出し前（HEAD の reverb_client.gd）と同じ入力。期待: 元と同じ文字列。
## Godot 4 の JSON.stringify は既定でキーをソートする（sort_keys = true）ので、元のリテラルの
## キー順ではなくアルファベット順で出る。元の実装も同じ呼び出しなので、出力は切り出し前と同一。
func test_messages_exact_strings() -> void:
	assert_str(ReverbProtocol.auth_body("1.2", "private-notification.42")).is_equal(
		'{"channel_name":"private-notification.42","socket_id":"1.2"}'
	)
	assert_str(ReverbProtocol.subscribe_message("ch", "a:b")).is_equal(
		'{"data":{"auth":"a:b","channel":"ch"},"event":"pusher:subscribe"}'
	)
	assert_str(ReverbProtocol.unsubscribe_message("ch")).is_equal(
		'{"data":{"channel":"ch"},"event":"pusher:unsubscribe"}'
	)
	assert_str(ReverbProtocol.pong_message()).is_equal('{"data":{},"event":"pusher:pong"}')


## ReverbClient.KNOWN_EVENTS は ReverbProtocol.KNOWN_EVENTS の別名のまま。
func test_known_events_alias() -> void:
	assert_array(ReverbClient.KNOWN_EVENTS).is_equal(ReverbProtocol.KNOWN_EVENTS)


## 元の実装と同じ挙動の固定（現状維持）。本文が JSON の null は parse エラー。
## auth が null のときは空文字と等しくないので成功扱いで返り、購読へ進んで _subscribe_channel の
## String 型引数で落ちる（元からの挙動）。
## 数値の auth は `auth == ""` が実行時エラー（float と String の比較）になる。これも元からの挙動で、
## テストでは実行時エラーを出せないため固定しない。
func test_parse_auth_response_odd_auth_keeps_original_behavior() -> void:
	var null_body := ReverbProtocol.parse_auth_response(_body("null"))
	assert_str(null_body["error"]).is_equal(ReverbProtocol.AUTH_ERROR_PARSE)
	var null_auth := ReverbProtocol.parse_auth_response(_body('{"auth":null}'))
	assert_str(null_auth["error"]).is_equal(ReverbProtocol.AUTH_ERROR_NONE)
	assert_that(null_auth["auth"]).is_null()
	var empty_auth := ReverbProtocol.parse_auth_response(_body('{"auth":""}'))
	assert_str(empty_auth["error"]).is_equal(ReverbProtocol.AUTH_ERROR_EMPTY)

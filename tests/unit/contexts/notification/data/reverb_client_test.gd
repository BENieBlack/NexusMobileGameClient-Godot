## ReverbClient（Reverb の接続・Pusher プロトコル・チャンネル認証の組み立て）のテスト。
##
## 旧 toast_test.gd の 4 テストの移設先（client-architecture S3）。実際の WebSocket 接続・HTTP 送信はしない
## （このファイルは _handle_message に文字列を渡して振り分けを確かめる。WebSocket の差し替えは reverb_client_socket_test.gd）。
## 再接続の状態遷移は reverb_client_socket_test.gd。実ネットワークでの動作は docs/DEVICE_CHECKS.md の C8・N2 で確認する。
## 翻訳移行（client-localization client_design.md 6 節 PR5）: 既定の題名（notification.realtime.default_title・
## _guild_title）は TranslationServer.translate(key) の戻り値（ja ロケール）と比較する。ロケールは before_test で
## ja に固定し、after_test で元に戻す（mailbox_text_test.gd と同じ考え方）。
extends GdUnitTestSuite

const ENDPOINT_WS := "ws://reverb.test:6001/app/k"
const ENDPOINT_AUTH := "http://api.test/broadcasting/auth"

var _client: ReverbClient
## notification_arrived・guild_notification_arrived で受けた [title, body, type]
var _personal: Array = []
var _guild: Array = []
var _saved_locale: String = ""


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	TranslationServer.set_locale(LocaleCode.DEFAULT)
	_personal = []
	_guild = []
	# AppContext の子 Node の代わりに、テストの子として作る（_process は走るが _ws が無いので何もしない）
	_client = auto_free(ReverbClient.new())
	add_child(_client)
	_client.notification_arrived.connect(
		func(title: String, body: String, type: String) -> void:
			_personal.append([title, body, type])
	)
	_client.guild_notification_arrived.connect(
		func(title: String, body: String, type: String) -> void: _guild.append([title, body, type])
	)


func after_test() -> void:
	TranslationServer.set_locale(_saved_locale)


## 前提: start 前の状態に、接続先・トークン・socket_id を直接入れる。操作: 認証要求を組み立てる。
## 期待: url は渡した endpoint の auth_url（直書きの localhost:8080 ではない）。ヘッダーに Bearer、
## 本文に socket_id とチャンネル名が入る。
func test_auth_request_uses_endpoint_auth_url() -> void:
	_client._endpoint = ReverbEndpoint.new(ENDPOINT_WS, ENDPOINT_AUTH)
	_client._access_token = "tok"
	_client._socket_id = "123.456"
	var request: Dictionary = _client._build_auth_request("private-notification.p1")
	assert_str(request["url"]).is_equal(ENDPOINT_AUTH)
	assert_array(Array(request["headers"])).contains(["Authorization: Bearer tok"])
	var body: Dictionary = JSON.parse_string(request["body"])
	assert_str(body["socket_id"]).is_equal("123.456")
	assert_str(body["channel_name"]).is_equal("private-notification.p1")


## 前提: endpoint が null。操作: start。期待: 接続を始めず（WebSocket を作らず）、保持もしない。
func test_start_without_endpoint_does_nothing() -> void:
	_client.start("p1", "tok", null)
	assert_object(_client._ws).is_null()
	assert_str(_client._user_id).is_equal("")


## 前提: 個人宛の notification.created（data は JSON 文字列）。操作: _handle_message。
## 期待: notification_arrived が title・body・type つきで 1 回出る。ギルド宛のシグナルは出ない。
## （EventBus への中継と toast → notification_received の順は AppContext のテスト）
func test_personal_notification_emits_notification_arrived() -> void:
	var data := JSON.stringify({"title": "t", "body": "b", "type": "friend_apply_received"})
	_client._handle_message(JSON.stringify({"event": "notification.created", "data": data}))
	assert_array(_personal).is_equal([["t", "b", "friend_apply_received"]])
	assert_array(_guild).is_empty()


## 前提: data が文字列でなく辞書のまま来る notification.created。期待: 同じく notification_arrived が出る。
func test_personal_notification_accepts_dictionary_data() -> void:
	var msg := {"event": "notification.created", "data": {"title": "t", "body": "b", "type": "x"}}
	_client._handle_message(JSON.stringify(msg))
	assert_array(_personal).is_equal([["t", "b", "x"]])


## 前提: ギルド全員宛の guild.notification。操作: _handle_message。
## 期待: notification_arrived は出ない（保存されず一覧に出ない。未読にならない）。guild_notification_arrived だけ出る。
func test_guild_notification_does_not_emit_notification_arrived() -> void:
	var data := JSON.stringify({"title": "g", "body": "b", "type": "guild_level_up"})
	_client._handle_message(JSON.stringify({"event": "guild.notification", "data": data}))
	assert_array(_personal).is_empty()
	assert_array(_guild).is_equal([["g", "b", "guild_level_up"]])


## 前提: 既定の題名のない通知。期待: 個人宛は notification.realtime.default_title、
## ギルド宛は notification.realtime.default_guild_title の ja 訳になる（旧の既定のまま。6 節 PR5）。
func test_missing_title_falls_back_to_default() -> void:
	_client._handle_message(JSON.stringify({"event": "notification.created", "data": "{}"}))
	_client._handle_message(JSON.stringify({"event": "guild.notification", "data": "{}"}))
	assert_array(_personal).is_equal(
		[[TranslationServer.translate("notification.realtime.default_title"), "", ""]]
	)
	assert_array(_guild).is_equal(
		[[TranslationServer.translate("notification.realtime.default_guild_title"), "", ""]]
	)


## 前提: 不正な JSON・未知のイベント。期待: 何も出さず、エラーにもならない。
func test_invalid_json_and_unknown_event_are_ignored() -> void:
	_client._handle_message("not json")
	_client._handle_message(JSON.stringify({"event": "pusher:something_else", "data": {}}))
	assert_array(_personal).is_empty()
	assert_array(_guild).is_empty()


## 前提: pusher:connection_established（data は JSON 文字列）。ID は未設定。
## 期待: socket_id を覚え、試行回数と ping タイマーを戻す。ID が無いので認証の HTTP は送らない。
func test_connection_established_keeps_socket_id() -> void:
	_client._reconnect.attempts = 3
	_client._ping_timer = 10.0
	var data := JSON.stringify({"socket_id": "1.2"})
	_client._handle_message(
		JSON.stringify({"event": "pusher:connection_established", "data": data})
	)
	assert_str(_client._socket_id).is_equal("1.2")
	assert_int(_client._reconnect.attempts).is_equal(0)
	assert_float(_client._ping_timer).is_equal(0.0)
	assert_object(_client._auth.personal_http).is_null()


## 前提: pusher:subscription_succeeded。期待: 購読済みになる。
func test_subscription_succeeded_marks_subscribed() -> void:
	_client._handle_message(
		JSON.stringify({"event": "pusher_internal:subscription_succeeded", "channel": "c"})
	)
	assert_bool(_client._is_subscribed).is_true()


## 前提: ping のタイマーが進んでいる。操作: pusher:ping（WebSocket は未接続なので送信は実際には行われない）。
## 期待: ping タイマーが 0 に戻る（タイムアウトで切らない）。
func test_ping_resets_timer() -> void:
	_client._ws = ReverbSocket.new()
	_client._ping_timer = 20.0
	_client._handle_message(JSON.stringify({"event": "pusher:ping", "data": {}}))
	assert_float(_client._ping_timer).is_equal(0.0)


## 前提: 接続中の状態（トークン・ID・socket_id）。操作: stop。
## 期待: 保持した値を空にし、再接続しない（待機中でも止める。セッション切れで繋ぎ直さない）。
func test_stop_clears_state_and_prevents_reconnect() -> void:
	_client._user_id = "p1"
	_client._access_token = "tok"
	_client._socket_id = "1.2"
	_client._reconnect.waiting = true
	_client.stop()
	assert_str(_client._user_id).is_equal("")
	assert_str(_client._access_token).is_equal("")
	assert_str(_client._socket_id).is_equal("")
	assert_bool(_client._reconnect.waiting).is_false()
	assert_object(_client._ws).is_null()
	assert_int(_client._reconnect.halt_reason).is_equal(ReverbReconnect.HaltReason.STOPPED)

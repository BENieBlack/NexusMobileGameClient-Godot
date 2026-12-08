## ReverbChannelAuth（チャンネル認証の送信と世代管理）の単体テスト。
##
## 目的: 現行の応答だけを呼び出し側へ渡し、旧い応答（世代違い・置き換え・破棄後）は捨てて解放することを固定する。
## 再現の方法: sender で送信先の HTTPRequest を捕まえ、request_completed を直接 emit する
##            （queue_free は次のフレームまで Node を残すので、同じフレームに応答が届く状況と同じ）。
extends GdUnitTestSuite

var _request: Dictionary = {}
var _host: Node
var _auth: ReverbChannelAuth
var _https: Array[HTTPRequest] = []
var _sent: Array = []
var _personal_done: Array = []
var _guild_done: Array = []


func before_test() -> void:
	_request = {"url": "https://x/auth", "headers": PackedStringArray(["h"]), "body": "b"}
	_host = auto_free(Node.new())
	add_child(_host)
	_auth = ReverbChannelAuth.new(_host)
	_https = []
	_sent = []
	_personal_done = []
	_guild_done = []


func _sender(http: HTTPRequest, url: String, headers: PackedStringArray, body: String) -> int:
	_https.append(http)
	_sent.append([url, headers, body])
	return OK


func _on_personal(result: int, code: int, body: PackedByteArray, channel: String) -> void:
	_personal_done.append([result, code, body.get_string_from_utf8(), channel])


func _on_guild(
	result: int, code: int, body: PackedByteArray, channel: String, http: HTTPRequest
) -> void:
	_guild_done.append([result, code, body.get_string_from_utf8(), channel, http])


func _send_personal(channel: String = "p") -> void:
	_auth.send_personal(channel, _request, _sender, _on_personal)


func _send_guild(channel: String = "g") -> void:
	_auth.send_guild(channel, _request, _sender, _on_guild)


func _complete(http: HTTPRequest, code: int = 200, body: String = "{}") -> void:
	http.request_completed.emit(
		HTTPRequest.RESULT_SUCCESS, code, PackedStringArray(), body.to_utf8_buffer()
	)


## 前提: 個人宛を送る。期待: 子として足され、request の中身が sender に渡り、personal_http が保持される。
func test_send_personal_adds_child_and_posts_request() -> void:
	_send_personal()
	assert_int(_https.size()).is_equal(1)
	assert_object(_https[0].get_parent()).is_same(_host)
	assert_object(_auth.personal_http).is_same(_https[0])
	assert_array(_sent[0]).is_equal(["https://x/auth", PackedStringArray(["h"]), "b"])


## 前提: 現行の個人宛の応答。期待: 結果とチャンネル名が渡る。HTTPRequest は呼び出し側の release まで保持。
func test_personal_current_response_is_forwarded() -> void:
	_send_personal("chan")
	_complete(_https[0], 200, '{"auth": "k:s"}')
	var expected := [HTTPRequest.RESULT_SUCCESS, 200, '{"auth": "k:s"}', "chan"]
	assert_array(_personal_done).is_equal([expected])
	assert_object(_auth.personal_http).is_same(_https[0])
	_auth.release_personal()
	assert_object(_auth.personal_http).is_null()
	assert_bool(_https[0].is_queued_for_deletion()).is_true()


## 前提: 失敗の応答（非 200）。期待: 部品は解釈せず、そのまま渡す（失敗の処理は呼び出し側）。
func test_personal_failure_response_is_forwarded_as_is() -> void:
	_send_personal()
	_complete(_https[0], 401)
	assert_int(_personal_done.size()).is_equal(1)
	assert_int(_personal_done[0][1]).is_equal(401)


## 前提: 個人宛を 2 回送る。期待: 古い方は解放され、古い応答は捨てる。新しい応答は通る。
func test_personal_resend_replaces_pending() -> void:
	_send_personal()
	_send_personal()
	assert_bool(_https[0].is_queued_for_deletion()).is_true()
	assert_object(_auth.personal_http).is_same(_https[1])
	_complete(_https[0])
	assert_int(_personal_done.size()).is_equal(0)
	assert_object(_auth.personal_http).is_same(_https[1])  # 新しい方は触らない
	_complete(_https[1])
	assert_int(_personal_done.size()).is_equal(1)


## 前提: 個人宛の応答待ちで discard_pending。期待: 世代が進み、解放され、同じフレームの応答は捨てる。
func test_personal_response_after_discard_is_dropped() -> void:
	_send_personal()
	var before := _auth.epoch
	_auth.discard_pending()
	assert_int(_auth.epoch).is_equal(before + 1)
	assert_object(_auth.personal_http).is_null()
	assert_bool(_https[0].is_queued_for_deletion()).is_true()
	_complete(_https[0])
	assert_int(_personal_done.size()).is_equal(0)


## 前提: discard_pending のあと新しく送る。期待: 旧い応答は捨て、新しい応答は通る。
func test_personal_new_send_after_discard_is_forwarded() -> void:
	_send_personal()
	_auth.discard_pending()
	_send_personal()
	_complete(_https[0])
	assert_int(_personal_done.size()).is_equal(0)
	_complete(_https[1])
	assert_int(_personal_done.size()).is_equal(1)


## 前提: ギルド宛の現行の応答。期待: guild_https から外れて、結果・チャンネル名・HTTPRequest が渡る。
func test_guild_current_response_is_forwarded_and_removed() -> void:
	_send_guild("presence-guild.7")
	assert_int(_auth.guild_https.size()).is_equal(1)
	_complete(_https[0], 200, '{"auth": "k:s"}')
	assert_int(_auth.guild_https.size()).is_equal(0)
	assert_int(_guild_done.size()).is_equal(1)
	assert_str(_guild_done[0][3]).is_equal("presence-guild.7")
	assert_object(_guild_done[0][4]).is_same(_https[0])


## 前提: ギルド宛の失敗の応答。期待: そのまま渡す（解釈しない）。
func test_guild_failure_response_is_forwarded_as_is() -> void:
	_send_guild()
	_complete(_https[0], 500, "not json")
	assert_int(_guild_done.size()).is_equal(1)
	assert_int(_guild_done[0][1]).is_equal(500)


## 前提: 同じチャンネルを 2 回送る。期待: 古い方は解放され、古い応答は捨てる。別チャンネルは別に持つ。
func test_guild_resend_same_channel_replaces_and_other_channels_coexist() -> void:
	_send_guild("a")
	_send_guild("a")
	_send_guild("b")
	assert_int(_auth.guild_https.size()).is_equal(2)
	assert_bool(_https[0].is_queued_for_deletion()).is_true()
	assert_bool(_https[1].is_queued_for_deletion()).is_false()
	_complete(_https[0])
	assert_int(_guild_done.size()).is_equal(0)
	_complete(_https[1])
	_complete(_https[2])
	assert_int(_guild_done.size()).is_equal(2)
	assert_int(_auth.guild_https.size()).is_equal(0)


## 前提: ギルド宛の応答待ちで discard_guild。期待: そのチャンネルだけ解放され、応答は捨てる。
func test_guild_response_after_discard_guild_is_dropped() -> void:
	_send_guild("a")
	_send_guild("b")
	_auth.discard_guild("a")
	_auth.discard_guild("none")  # 無ければ何もしない
	assert_bool(_https[0].is_queued_for_deletion()).is_true()
	assert_int(_auth.guild_https.size()).is_equal(1)
	_complete(_https[0])
	assert_int(_guild_done.size()).is_equal(0)
	_complete(_https[1])
	assert_int(_guild_done.size()).is_equal(1)


## 前提: 個人・ギルドの応答待ちで discard_pending。期待: すべて解放・空になり、応答は捨てる。
func test_discard_pending_frees_personal_and_all_guilds() -> void:
	_send_personal()
	_send_guild("a")
	_send_guild("b")
	_auth.discard_pending()
	for http in _https:
		assert_bool(http.is_queued_for_deletion()).is_true()
	assert_int(_auth.guild_https.size()).is_equal(0)
	for http in _https:
		_complete(http)
	assert_int(_personal_done.size()).is_equal(0)
	assert_int(_guild_done.size()).is_equal(0)

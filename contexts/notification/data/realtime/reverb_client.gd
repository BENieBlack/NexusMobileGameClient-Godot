## Reverb（Pusher プロトコルの WebSocket）への接続と、通知の受信（notification の data 層）。
##
## 目的: 旧 Toast が持っていた通信（接続・受信・再接続・チャンネル認証・購読）をここへ移したもの
##       （client-architecture S3。設計 2-3）。処理は関数単位でそのまま移し、型だけ付けた。
##       受け取った通知は、2 つのシグナルで外へ知らせる。トーストにして出すのも、EventBus へ載せるのも
##       ここではしない（data 層はオートロード名を参照できない。依存チェック A1）。AppContext が中継する。
## シグナル:
##   notification_arrived(title, body, type)        個人宛（notification.created）。トースト + 未読の対象
##   guild_notification_arrived(title, body, type)  ギルド全員宛（guild.notification）。トーストだけ。
##                                                  保存されず一覧に出ないので未読にしない（挙動は旧のまま）
## 公開メソッド:
##   start(user_id, access_token, endpoint)  login 成功後に呼ぶ。接続先が null なら何もしない
##   stop()                                  切断する。再接続もしない（セッション切れで呼ぶ。画面復帰でも再開しない）
##   set_access_token(token)                 チャンネル認証に使うアクセストークンを差し替える（再開の前に AppContext が渡す）
##   subscribe_guild / unsubscribe_guild     ギルド加入・脱退用。今は呼ぶ箇所が無いが、挙動を変えずに残してある
## 注意:
##   - チャンネル認証（POST /broadcasting/auth）は API の /api の外にあり ApiClient に通せないため、
##     この Node が自分の HTTPRequest で行う（architecture.md 11 節の例外。設計 Q16）
##   - 製品の通信の安全（release-transport-security 設計 2-1）: 製品（allow_insecure が偽）では wss / https 以外へ
##     接続・認証しない。出口 3 点（WebSocket の接続前 _do_connect、チャンネル認証の 2 送信点 =
##     _authenticate_channel と subscribe_guild。後者 2 つは _build_auth_request に検査を寄せる）。違反は
##     画面に出さず、ログを 1 回（URL・app_key は出さない）。HTTP の API には影響しない。debug は ws / http も通る
##   - 差し替え口（テスト用。製品のコードは設定しない。allow_insecure と同じ扱い）: WebSocket は socket_factory
##     （既定は ReverbSocket = WebSocketPeer の薄い包み）、認証の POST は auth_post_sender
##     （既定は HTTPRequest.request）。
##     WebSocketPeer・HTTPRequest のメソッドは仮想でなく継承では差し替えられないため、Callable で生成・送信を渡す。
##     時間は _process(delta) をテストから呼んで進める（実時間を待たない）
##   - 画面復帰での再開（client_design.md 5-5。要件 F10・F13）: 再試行が尽きて止まった（RETRY_EXHAUSTED）・
##     チャンネル認証に失敗して購読できていない（SUBSCRIBE_FAILED）ときだけ、NOTIFICATION_APPLICATION_RESUMED で
##     試行回数 0 から繋ぎ直す（FOCUS_IN は受けない）。接続中・待機中・stop() 後・ログイン前・wss 以外の拒否では何もしない。
##     再開の合図は resumed シグナル（未読の点の確認は AppContext が行う。ここは UseCase も EventBus も呼ばない）
##   - _process で受信するので、AppContext の子 Node として置く。_ready では接続しない
class_name ReverbClient
extends Node

## 個人宛の通知が届いた（トーストを出し、未読ありにする）
signal notification_arrived(title: String, body: String, type: String)
## ギルド全員宛の通知が届いた（トーストだけ。未読にはしない）
signal guild_notification_arrived(title: String, body: String, type: String)

## 再開の開始を知らせる（画面復帰で繋ぎ直すとき 1 回。無視する状態では出ない）。
## 受け手（AppContext）は、このシグナルの中で set_access_token を呼んでよい（接続の前に同期で出る）
signal resumed

## 「再接続しない」理由。_reconnect_attempts は回数だけを数え、止まった理由はこちらで持つ
## （stop() と再試行切れを区別し、再開してよい状態を見分けるため）
enum HaltReason {
	NOT_STARTED,  ## start() 前（再開しない）
	NONE,  ## 動いている（接続中・待機中・購読済み・購読の応答待ち）
	STOPPED,  ## stop() 後（再開しない。次の start() まで）
	TRANSPORT_REFUSED,  ## 製品で wss 以外を拒否した（再開しない。同じ検査で拒否されるだけ）
	RETRY_EXHAUSTED,  ## 再試行が尽きて止まった（再開する）
	SUBSCRIBE_FAILED,  ## 接続したがチャンネル認証に失敗し購読できていない（再開する）
}

const PING_TIMEOUT_SEC := 35.0  # ping未到達でタイムアウトとみなす秒数
const RECONNECT_DELAY_SEC := 3.0  # 再接続待機秒数
const MAX_RECONNECT_ATTEMPTS := 5  # 最大再接続試行回数
## ログに名前を出してよいイベント（_handle_message が扱うもの）
const KNOWN_EVENTS: Array[String] = [
	"pusher:connection_established",
	"pusher_internal:subscription_succeeded",
	"pusher:ping",
	"notification.created",
	"guild.notification",
]

## http / ws を許すか。既定は TransportPolicy.allow_insecure_default()（debug ビルドで真）。
## テストが製品相当（偽）を作るために差し替える。製品のコードは設定しない
var allow_insecure: bool = TransportPolicy.allow_insecure_default()

## WebSocket の生成。既定は実物（ReverbSocket）。テストが偽の物を返す Callable（() -> ReverbSocket）に差し替える
var socket_factory: Callable = func() -> ReverbSocket: return ReverbSocket.new()

## チャンネル認証の POST の送信。引数は (http: HTTPRequest, url, headers, body)、戻り値は request の結果（int）。
## テストが、実ネットワークへ送らず記録する Callable に差し替える
var auth_post_sender: Callable = func(
	http: HTTPRequest, url: String, headers: PackedStringArray, body: String
) -> int:
	return http.request(url, headers, HTTPClient.METHOD_POST, body)

var _ws: ReverbSocket = null
var _socket_id: String = ""
var _is_subscribed: bool = false
var _reconnect_attempts: int = 0  # 再接続の試行回数だけ（止まった理由は _halt_reason）
var _halt_reason: HaltReason = HaltReason.NOT_STARTED
var _reconnect_timer: float = 0.0
var _is_reconnecting: bool = false
var _ping_timer: float = 0.0

## 検査で止めたことのログを 1 回だけ出すためのフラグ
var _transport_error_logged: bool = false

# チャンネル認証用の一時 HTTPRequest
var _auth_http: HTTPRequest = null

## 接続の世代。stop()・切断・接続のやり直しで進める。認証の POST を送った時点の世代を応答の closure が持ち、
## 応答が届いたときに世代が違えば（旧い接続への応答）購読を送らず捨てる。socket_id は接続ごとに変わり、
## 旧い応答の auth は新しい接続では使えないため。stop() 後の応答で _ws が null のまま送ることも防ぐ
var _connection_epoch: int = 0

## 応答待ちのギルド認証の HTTPRequest（チャンネル名 → HTTPRequest）。stop()・切断・脱退で捨てる
var _guild_https: Dictionary = {}

# start で受け取った、チャンネル認証に使うプレイヤー ID とアクセストークン、接続先と認証先
var _endpoint: ReverbEndpoint = null
var _user_id: String = ""
var _access_token: String = ""


## 画面復帰（アプリが前面へ戻った）で再開する。FOCUS_IN（ウィンドウのフォーカス）は受けない。
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED:
		_resume_if_halted()


func _process(delta: float) -> void:
	# 再接続待機中
	if _is_reconnecting:
		_reconnect_timer -= delta
		if _reconnect_timer <= 0.0:
			_is_reconnecting = false
			_do_connect()
		return

	# WebSocket が未接続なら何もしない
	if _ws == null:
		return

	_ws.poll()

	var state: int = _ws.get_ready_state()
	match state:
		WebSocketPeer.STATE_OPEN:
			_ping_timer += delta
			if _ping_timer >= PING_TIMEOUT_SEC:
				print("[Reverb] Ping タイムアウト - 再接続")
				_handle_disconnect()
				return
			# 受信パケットを処理
			# 防御: 受け手が受信の処理中に stop() を呼ぶと _ws が null になる（現状、その経路があるかは未確認）
			while _ws != null and _ws.get_available_packet_count() > 0:
				var raw: PackedByteArray = _ws.get_packet()
				_handle_message(raw.get_string_from_utf8())

		WebSocketPeer.STATE_CLOSING, WebSocketPeer.STATE_CLOSED:
			print("[Reverb] WebSocket が切断されました")
			_handle_disconnect()


# ============================================================
# 公開メソッド
# ============================================================


## Reverb への接続を開始する（ログイン完了後に呼ぶ）。
## 引数: user_id は private-notification.<user_id> のチャンネル名に、access_token は認証 API の Bearer に使う。
## endpoint は WebSocket の接続先と認証 URL。
func start(user_id: String, access_token: String, endpoint: ReverbEndpoint) -> void:
	if endpoint == null:
		push_warning("[Reverb] Reverb の接続先が渡されていないため接続しません")
		return
	_user_id = user_id
	_access_token = access_token
	_endpoint = endpoint
	_reconnect_attempts = 0
	_halt_reason = HaltReason.NONE
	_do_connect()


## チャンネル認証に使うアクセストークンを差し替える。再開の前に、最新のものを受け取るために使う。
## 空文字は無視する（session_expired 後は stop() 済みで、再開もしない）
func set_access_token(access_token: String) -> void:
	if access_token == "":
		return
	_access_token = access_token


## Reverb から切断する
func stop() -> void:
	_halt_reason = HaltReason.STOPPED  # 再接続も、画面復帰の再開もしない
	# 旧セッションの認証の応答が、のちの start() の新しい接続の状態を変えないよう、通信中の HTTPRequest を捨てる
	# （個人・ギルドの両方）
	_discard_pending_auth()
	if _ws != null:
		_ws.close()
		_ws = null
	_socket_id = ""
	_is_subscribed = false
	# 再接続の待機中だったら、それも止める（切断後に勝手に繋ぎ直さない）
	_is_reconnecting = false
	_user_id = ""
	_access_token = ""
	print("[Reverb] WebSocket を切断しました")


## ギルドに加入したときに呼び出す（presence-guild.{guild_id} を購読する）
func subscribe_guild(guild_id: int) -> void:
	if _socket_id == "" or _access_token == "":
		push_warning("[Reverb] 接続の識別子またはトークンが未設定のため guild チャンネル購読できません")
		return

	var channel_name := "presence-guild." + str(guild_id)
	var request := _build_auth_request(channel_name)
	if request.is_empty():
		return  # 製品で認証 URL が https でない（送らない）
	print("[Reverb] ギルドチャンネル認証リクエスト送信")

	# presence チャンネルも認証が必要なため HTTPRequest で auth を取得する
	if _guild_https.has(channel_name):
		_guild_https[channel_name].queue_free()  # 同じチャンネルの応答待ちは新しい方に置き換える
	var auth_http := HTTPRequest.new()
	add_child(auth_http)
	_guild_https[channel_name] = auth_http
	var epoch := _connection_epoch
	auth_http.request_completed.connect(
		func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
			# 旧い接続・stop()・脱退のあとに届いた応答は捨てる
			if epoch != _connection_epoch or _guild_https.get(channel_name) != auth_http:
				auth_http.queue_free()
				return
			_guild_https.erase(channel_name)
			_on_guild_auth_completed(result, code, body, channel_name, auth_http)
	)

	var url: String = request["url"]
	var headers: PackedStringArray = request["headers"]
	var body: String = request["body"]
	auth_post_sender.call(auth_http, url, headers, body)


## ギルドから脱退したときに呼び出す（presence-guild.{guild_id} の購読を解除する）
func unsubscribe_guild(guild_id: int) -> void:
	# 応答待ちの購読があれば、脱退後に届いて購読し直さないよう捨てる
	var pending_channel := "presence-guild." + str(guild_id)
	if _guild_https.has(pending_channel):
		_guild_https[pending_channel].queue_free()
		_guild_https.erase(pending_channel)
	if _ws == null or _ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		push_warning("[Reverb] WebSocket 未接続のためギルドチャンネル購読解除できません")
		return

	var channel_name := "presence-guild." + str(guild_id)
	var msg := JSON.stringify({"event": "pusher:unsubscribe", "data": {"channel": channel_name}})
	_ws.send_text(msg)
	print("[Reverb] ギルドチャンネル購読解除")


# ============================================================
# WebSocket 接続処理
# ============================================================
func _do_connect() -> void:
	_discard_pending_auth()
	_socket_id = ""
	_is_subscribed = false
	_ping_timer = 0.0

	# 製品で wss 以外（reverb_scheme の不正値が解決された ws を含む）なら、接続せず、再接続もしない。
	# 画面には出さない（通知は付加機能）
	if not _passes_transport_policy(_endpoint.ws_url):
		_ws = null
		_halt_reason = HaltReason.TRANSPORT_REFUSED
		return

	_ws = socket_factory.call()
	var err: int = _ws.connect_to_url(_endpoint.ws_url)
	if err != OK:
		push_warning("[Reverb] WebSocket 接続失敗（err=%d）" % err)
		_handle_disconnect()
		return
	# 接続先（app_key を含む）はログに出さない
	print("[Reverb] WebSocket 接続中")


## url が通信の安全の規則（製品は https / wss のみ）に合うか。違反ならログを 1 回出して偽（URL は出さない）。
func _passes_transport_policy(url: String) -> bool:
	if TransportPolicy.is_allowed(url, allow_insecure):
		return true
	if not _transport_error_logged:
		_transport_error_logged = true
		push_error("[Reverb] 接続先が wss / https ではないため、通知に接続しません（製品ビルドは wss / https のみ）")
	return false


## 応答待ちの認証（個人・ギルド）を、旧い接続のものとして捨てる。世代を進めるので、同じフレームに届いて
## closure が走る応答も捨てられる（queue_free は次のフレームまで Node を残すため）
func _discard_pending_auth() -> void:
	_connection_epoch += 1
	if _auth_http != null:
		_auth_http.queue_free()
		_auth_http = null
	for http: HTTPRequest in _guild_https.values():
		http.queue_free()
	_guild_https.clear()


func _handle_disconnect() -> void:
	_discard_pending_auth()
	_ws = null
	_socket_id = ""
	_is_subscribed = false

	if _reconnect_attempts >= MAX_RECONNECT_ATTEMPTS:
		push_warning("[Reverb] 最大再接続回数に達しました。接続を停止します")
		_halt_reason = HaltReason.RETRY_EXHAUSTED  # 次の画面復帰で再開できる
		return

	_halt_reason = HaltReason.NONE  # 再接続の流れに入る（SUBSCRIBE_FAILED からの切断も含む）
	_reconnect_attempts += 1
	_reconnect_timer = RECONNECT_DELAY_SEC
	_is_reconnecting = true
	print(
		(
			"[Reverb] %d 秒後に再接続します（試行 %d/%d）"
			% [RECONNECT_DELAY_SEC, _reconnect_attempts, MAX_RECONNECT_ATTEMPTS]
		)
	)


## 画面復帰の再開。再開してよいのは RETRY_EXHAUSTED と SUBSCRIBE_FAILED だけ（設計 5-5 (i) の表）。
## 接続中・待機中（NONE）・STOPPED・NOT_STARTED・TRANSPORT_REFUSED は何もしない（復帰の連打もこれで抑える）。
func _resume_if_halted() -> void:
	if _endpoint == null:
		return
	if _halt_reason != HaltReason.RETRY_EXHAUSTED and _halt_reason != HaltReason.SUBSCRIBE_FAILED:
		return
	# 購読できていない接続は OPEN のまま残っているので、閉じて同じ手順で繋ぎ直す（最新のトークンで認証し直すため）
	if _ws != null:
		_ws.close()
		_ws = null
	_reconnect_attempts = 0
	_halt_reason = HaltReason.NONE
	_is_reconnecting = false
	print("[Reverb] 画面復帰のため再開します")
	# 先に知らせる。受け手が set_access_token で最新のトークンを渡せるのは、接続後の認証より前（同期）
	resumed.emit()
	_do_connect()


# ============================================================
# メッセージ処理（Pusherプロトコル）
# ============================================================
func _handle_message(raw: String) -> void:
	var msg: Variant = JSON.parse_string(raw)
	if msg == null:
		push_warning("[Reverb] 受信メッセージの JSON パースに失敗しました")
		return

	var event: Variant = msg.get("event", "")
	# イベント名は、コードが扱う固定の名前だけ出す（受信本文由来の文字列は出さない）
	if event in KNOWN_EVENTS:
		print("[Reverb] イベント受信: ", event)

	match event:
		"pusher:connection_established":
			_on_connection_established(msg)
		"pusher_internal:subscription_succeeded":
			_on_subscription_succeeded(msg)
		"pusher:ping":
			_send_pong()
		"notification.created":
			_on_notification_created(msg)
		"guild.notification":
			_handle_guild_notification(msg)
		_:
			print("[Reverb] 未処理のイベントを受信しました")


func _on_connection_established(msg: Dictionary) -> void:
	# data フィールドは JSON 文字列なので二重デコード
	var data_raw: Variant = msg.get("data", "")
	var data: Dictionary = {}
	if typeof(data_raw) == TYPE_STRING:
		var parsed: Variant = JSON.parse_string(data_raw)
		if parsed != null:
			data = parsed
	elif typeof(data_raw) == TYPE_DICTIONARY:
		data = data_raw

	_socket_id = data.get("socket_id", "")
	_reconnect_attempts = 0  # 接続成功で試行回数リセット
	_ping_timer = 0.0
	print("[Reverb] 接続確立")

	# プライベートチャンネル認証を行う
	_authenticate_channel()


func _authenticate_channel() -> void:
	if _socket_id == "" or _user_id == "":
		push_warning("[Reverb] 接続の識別子またはプレイヤー ID が未設定のため認証できません")
		return

	var channel_name := "private-notification." + _user_id

	var request := _build_auth_request(channel_name)
	if request.is_empty():
		return  # 製品で認証 URL が https でない（送らない）

	# 一時 HTTPRequest で認証APIを叩く
	if _auth_http != null:
		_auth_http.queue_free()
	var http := HTTPRequest.new()
	_auth_http = http
	add_child(http)
	var epoch := _connection_epoch
	http.request_completed.connect(
		func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
			# 旧い接続・stop() のあとに届いた応答は捨てる（新しい接続の _auth_http も触らない）
			if epoch != _connection_epoch or _auth_http != http:
				http.queue_free()
				return
			_on_auth_completed(result, code, body, channel_name)
	)

	var url: String = request["url"]
	var headers: PackedStringArray = request["headers"]
	var body: String = request["body"]

	print("[Reverb] チャンネル認証リクエスト送信")
	auth_post_sender.call(http, url, headers, body)


## チャンネル認証の POST の組み立て（送信はしない）。url は endpoint の auth_url、
## ヘッダーはアクセストークンの Bearer、本文は socket_id とチャンネル名。
## 認証 URL を TransportPolicy で検査し、製品で https 以外なら**空の辞書**を返す（2 つの送信点が送らない。
## ログは 1 回。URL・トークンは出さない）。
func _build_auth_request(channel_name: String) -> Dictionary:
	if not _passes_transport_policy(_endpoint.auth_url):
		return {}
	return {
		"url": _endpoint.auth_url,
		"headers":
		PackedStringArray(
			[
				"Content-Type: application/json",
				"Accept: application/json",
				"Authorization: Bearer " + _access_token
			]
		),
		"body": JSON.stringify({"socket_id": _socket_id, "channel_name": channel_name}),
	}


func _on_auth_completed(
	result: int, code: int, body: PackedByteArray, channel_name: String
) -> void:
	if _auth_http != null:
		_auth_http.queue_free()
		_auth_http = null

	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		push_warning("[Reverb] チャンネル認証失敗: result=%d code=%d" % [result, code])
		_mark_subscribe_failed()
		return

	var res: Variant = JSON.parse_string(body.get_string_from_utf8())
	if res == null:
		push_warning("[Reverb] 認証レスポンスのパースに失敗しました")
		_mark_subscribe_failed()
		return

	var auth_str: Variant = res.get("auth", "")
	if auth_str == "":
		push_warning("[Reverb] 認証レスポンスの auth が空です")
		_mark_subscribe_failed()
		return

	print("[Reverb] チャンネル認証成功。subscribe 送信")
	_subscribe_channel(channel_name, auth_str)


## 個人チャンネルの認証が失敗した。WebSocket は OPEN のまま購読されないので、無視される「接続中」に
## 入れず SUBSCRIBE_FAILED にする（次の画面復帰で繋ぎ直す）。動いている接続（NONE かつ _ws あり）のときだけ。
## stop() 後・切断後に遅れて届いた応答では、状態を変えない
func _mark_subscribe_failed() -> void:
	if _halt_reason == HaltReason.NONE and _ws != null:
		_halt_reason = HaltReason.SUBSCRIBE_FAILED


func _subscribe_channel(channel_name: String, auth_str: String) -> void:
	if _ws == null:
		# 切断・stop() との競合（世代で捨てきれなかった分）。送る相手がいない
		push_warning("[Reverb] WebSocket が無いため購読を送れません")
		return
	var msg := JSON.stringify(
		{"event": "pusher:subscribe", "data": {"channel": channel_name, "auth": auth_str}}
	)
	_ws.send_text(msg)


func _on_subscription_succeeded(_msg: Dictionary) -> void:
	_is_subscribed = true
	if _halt_reason == HaltReason.SUBSCRIBE_FAILED:
		_halt_reason = HaltReason.NONE
	print("[Reverb] チャンネル購読成功")


func _send_pong() -> void:
	_ping_timer = 0.0  # タイムアウトタイマーをリセット
	var msg := JSON.stringify({"event": "pusher:pong", "data": {}})
	_ws.send_text(msg)
	print("[Reverb] Pong 送信")


func _on_notification_created(msg: Dictionary) -> void:
	# data フィールドは JSON 文字列の場合があるので二重デコード
	var data_raw: Variant = msg.get("data", "")
	var data: Dictionary = {}
	if typeof(data_raw) == TYPE_STRING:
		var parsed: Variant = JSON.parse_string(data_raw)
		if parsed != null:
			data = parsed
	elif typeof(data_raw) == TYPE_DICTIONARY:
		data = data_raw

	var title: Variant = data.get("title", "通知")
	var body: Variant = data.get("body", "")
	var type: Variant = data.get("type", "")

	print("[Reverb] 通知受信")
	notification_arrived.emit(title, body, str(type))


# ギルドチャンネル認証完了時の処理
func _on_guild_auth_completed(
	result: int, code: int, body: PackedByteArray, channel_name: String, auth_http: HTTPRequest
) -> void:
	auth_http.queue_free()

	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		push_warning("[Reverb] ギルドチャンネル認証失敗: result=%d code=%d" % [result, code])
		return

	var res: Variant = JSON.parse_string(body.get_string_from_utf8())
	if res == null:
		push_warning("[Reverb] ギルドチャンネル認証レスポンスのパースに失敗しました")
		return

	var auth_str: Variant = res.get("auth", "")
	if auth_str == "":
		push_warning("[Reverb] ギルドチャンネル認証レスポンスの auth が空です")
		return

	print("[Reverb] ギルドチャンネル認証成功。subscribe 送信")
	_subscribe_channel(channel_name, auth_str)


# guild.notification イベントを受信したときの処理
func _handle_guild_notification(msg: Dictionary) -> void:
	# data フィールドは JSON 文字列の場合があるので二重デコード
	var data_raw: Variant = msg.get("data", "")
	var data: Dictionary = {}
	if typeof(data_raw) == TYPE_STRING:
		var parsed: Variant = JSON.parse_string(data_raw)
		if parsed != null:
			data = parsed
	elif typeof(data_raw) == TYPE_DICTIONARY:
		data = data_raw

	var title: Variant = data.get("title", "ギルド通知")
	var body: Variant = data.get("body", "")
	var type: Variant = data.get("type", "")

	print("[Reverb] ギルド通知受信")
	guild_notification_arrived.emit(title, body, str(type))

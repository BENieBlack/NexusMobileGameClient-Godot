## Reverb（Pusher プロトコルの WebSocket）への接続と、通知の受信（notification の data 層）。
##
## 目的: 旧 Toast が持っていた通信（接続・受信・再接続・チャンネル認証・購読）をここへ移したもの（設計 2-3）。
##       受け取った通知は 2 つのシグナルで外へ知らせる。トースト・EventBus はここではしない
##       （data 層はオートロード名を参照できない。依存チェック A1）。AppContext が中継する。
## シグナル:
##   notification_arrived(title, body, type)        個人宛（notification.created）。トースト + 未読の対象
##   guild_notification_arrived(title, body, type)  ギルド全員宛（guild.notification）。トーストだけ（保存されず未読にしない）
## 公開メソッド:
##   start(user_id, access_token, endpoint)  login 成功後に呼ぶ。接続先が null なら何もしない
##   stop()                                  切断する。再接続も画面復帰の再開もしない（セッション切れで呼ぶ）
##   set_access_token(token)                 認証に使うアクセストークンの差し替え（再開の前に AppContext が渡す）
##   subscribe_guild / unsubscribe_guild     ギルド加入・脱退用。今は呼ぶ箇所が無いが残してある
## 注意:
##   - チャンネル認証（POST /broadcasting/auth）は /api の外にあり ApiClient に通せないため、この Node が自分の
##     HTTPRequest で行う（architecture.md 11 節の例外。設計 Q16）。送信・応答待ち・世代の管理は ReverbChannelAuth
##     （_auth）。応答の解釈（成功・失敗・警告・購読）はここに残す
##   - 製品の通信の安全（release-transport-security 設計 2-1）: 製品（allow_insecure が偽）では wss / https 以外へ
##     接続・認証しない。出口 3 点（接続前 _do_connect、認証の 2 送信点 = _authenticate_channel と subscribe_guild。
##     後者は _build_auth_request に検査を寄せる）。違反は画面に出さず、ログを 1 回（URL・app_key は出さない）
##   - 差し替え口（テスト用。製品のコードは設定しない）: WebSocket は socket_factory（既定は ReverbSocket）、
##     認証の POST は auth_post_sender（既定は HTTPRequest.request）。メソッドは仮想でなく継承で差し替えられないため
##     Callable で渡す。時間は _process(delta) をテストから呼んで進める（実時間を待たない）
##   - 再接続・再開の判断（試行回数・待機・止まった理由 HaltReason）は ReverbReconnect（_reconnect）。接続・切断はここ
##   - 画面復帰での再開（client_design.md 5-5。要件 F10・F13）: RETRY_EXHAUSTED・SUBSCRIBE_FAILED のときだけ、
##     NOTIFICATION_APPLICATION_RESUMED（FOCUS_IN は受けない）で試行回数 0 から繋ぎ直す。それ以外では何もしない。
##     再開の合図は resumed シグナル（未読の点の確認は AppContext。ここは UseCase も EventBus も呼ばない）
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

const PING_TIMEOUT_SEC := 35.0  # ping未到達でタイムアウトとみなす秒数
const RECONNECT_DELAY_SEC := ReverbReconnect.DELAY_SEC  # 再接続待機秒数
const MAX_RECONNECT_ATTEMPTS := ReverbReconnect.MAX_ATTEMPTS  # 最大再接続試行回数
## ログに名前を出してよいイベント（_handle_message が扱うもの）
const KNOWN_EVENTS: Array[String] = ReverbProtocol.KNOWN_EVENTS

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

## 再接続・再開の管理（試行回数・待機・止まった理由。判断だけで、接続・切断はここが行う）
var _reconnect := ReverbReconnect.new()
var _ping_timer: float = 0.0

## 検査で止めたことのログを 1 回だけ出すためのフラグ
var _transport_error_logged: bool = false

## チャンネル認証の送信と、応答待ち・世代の管理（HTTPRequest は自分の子として足される）。
## 世代は stop()・切断・接続のやり直しで進み、旧い接続への応答（socket_id が違い、auth は使えない）や
## stop() 後の応答（_ws が null のまま送ってしまう）を、購読を送らず捨てる
var _auth := ReverbChannelAuth.new(self)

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
	if _reconnect.waiting:
		if _reconnect.advance(delta):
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


## Reverb への接続を開始する（ログイン完了後に呼ぶ）。
## 引数: user_id は private-notification.<user_id> のチャンネル名に、access_token は認証 API の Bearer に使う。
## endpoint は WebSocket の接続先と認証 URL。
func start(user_id: String, access_token: String, endpoint: ReverbEndpoint) -> void:
	if endpoint == null:
		push_error("[Reverb] Reverb の接続先が渡されていないため接続しません")
		return
	_user_id = user_id
	_access_token = access_token
	_endpoint = endpoint
	_reconnect.start()
	_do_connect()


## チャンネル認証に使うアクセストークンを差し替える。再開の前に、最新のものを受け取るために使う。
## 空文字は無視する（session_expired 後は stop() 済みで、再開もしない）
func set_access_token(access_token: String) -> void:
	if access_token == "":
		return
	_access_token = access_token


## Reverb から切断する
func stop() -> void:
	_reconnect.stop()  # 再接続も、画面復帰の再開もしない（待機中なら、それも止める）
	# 旧セッションの認証の応答が、のちの start() の新しい接続の状態を変えないよう、通信中の HTTPRequest を捨てる
	# （個人・ギルドの両方）
	_auth.discard_pending()
	if _ws != null:
		_ws.close()
		_ws = null
	_socket_id = ""
	_is_subscribed = false
	_user_id = ""
	_access_token = ""
	print("[Reverb] WebSocket を切断しました")


## ギルドに加入したときに呼び出す（presence-guild.{guild_id} を購読する）
func subscribe_guild(guild_id: int) -> void:
	if _socket_id == "" or _access_token == "":
		push_warning("[Reverb] 接続の識別子またはトークンが未設定のため guild チャンネル購読できません")
		return

	var channel_name := ReverbProtocol.guild_channel(guild_id)
	var request := _build_auth_request(channel_name)
	if request.is_empty():
		return  # 製品で認証 URL が https でない（送らない）
	print("[Reverb] ギルドチャンネル認証リクエスト送信")

	# presence チャンネルも認証が必要なため HTTPRequest で auth を取得する
	_auth.send_guild(channel_name, request, auth_post_sender, _on_guild_auth_completed)


## ギルドから脱退したときに呼び出す（presence-guild.{guild_id} の購読を解除する）
func unsubscribe_guild(guild_id: int) -> void:
	# 応答待ちの購読があれば、脱退後に届いて購読し直さないよう捨てる
	_auth.discard_guild(ReverbProtocol.guild_channel(guild_id))
	if _ws == null or _ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		push_warning("[Reverb] WebSocket 未接続のためギルドチャンネル購読解除できません")
		return

	var channel_name := ReverbProtocol.guild_channel(guild_id)
	_ws.send_text(ReverbProtocol.unsubscribe_message(channel_name))
	print("[Reverb] ギルドチャンネル購読解除")


func _do_connect() -> void:
	_auth.discard_pending()
	_socket_id = ""
	_is_subscribed = false
	_ping_timer = 0.0

	# 製品で wss 以外（reverb_scheme の不正値が解決された ws を含む）なら、接続せず、再接続もしない。
	# 画面には出さない（通知は付加機能）
	if not _passes_transport_policy(_endpoint.ws_url):
		_ws = null
		_reconnect.refuse_transport()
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


func _handle_disconnect() -> void:
	_auth.discard_pending()
	_ws = null
	_socket_id = ""
	_is_subscribed = false
	_reconnect.on_disconnected()  # 上限なら止まる（次の画面復帰で再開）、でなければ待機に入る


## 画面復帰の再開。再開してよいのは RETRY_EXHAUSTED と SUBSCRIBE_FAILED だけ（設計 5-5 (i) の表）。
## 接続中・待機中（NONE）・STOPPED・NOT_STARTED・TRANSPORT_REFUSED は何もしない（復帰の連打もこれで抑える）。
func _resume_if_halted() -> void:
	if _endpoint == null:
		return
	if not _reconnect.can_resume():
		return
	# 購読できていない接続は OPEN のまま残っているので、閉じて同じ手順で繋ぎ直す（最新のトークンで認証し直すため）
	if _ws != null:
		_ws.close()
		_ws = null
	_reconnect.resume()
	print("[Reverb] 画面復帰のため再開します")
	# 先に知らせる。受け手が set_access_token で最新のトークンを渡せるのは、接続後の認証より前（同期）
	resumed.emit()
	_do_connect()


func _handle_message(raw: String) -> void:
	var msg: Variant = ReverbProtocol.parse_message(raw)
	if msg == null:
		push_warning("[Reverb] 受信メッセージの JSON パースに失敗しました")
		return

	var event: Variant = ReverbProtocol.event_of(msg)
	# イベント名は、コードが扱う固定の名前だけ出す（受信本文由来の文字列は出さない）
	if ReverbProtocol.is_known_event(event):
		print("[Reverb] イベント受信: ", event)

	match event:
		ReverbProtocol.EVENT_CONNECTION_ESTABLISHED:
			_on_connection_established(msg)
		ReverbProtocol.EVENT_SUBSCRIPTION_SUCCEEDED:
			_on_subscription_succeeded(msg)
		ReverbProtocol.EVENT_PING:
			_send_pong()
		ReverbProtocol.EVENT_NOTIFICATION_CREATED:
			_on_notification_created(msg)
		ReverbProtocol.EVENT_GUILD_NOTIFICATION:
			_handle_guild_notification(msg)
		_:
			print("[Reverb] 未処理のイベントを受信しました")


func _on_connection_established(msg: Dictionary) -> void:
	# data フィールドは JSON 文字列の場合があるので二重デコード
	var data := ReverbProtocol.decode_data(msg)

	_socket_id = data.get("socket_id", "")
	_reconnect.on_connected()  # 接続成功で試行回数リセット
	_ping_timer = 0.0
	print("[Reverb] 接続確立")

	# プライベートチャンネル認証を行う
	_authenticate_channel()


func _authenticate_channel() -> void:
	if _user_id == "":
		push_error("[Reverb] プレイヤー ID が未設定のため認証できません")  # 呼び出し側のバグ
		return
	if _socket_id == "":
		push_warning("[Reverb] 接続の識別子が未設定のため認証できません")  # 接続確立前などタイミング次第
		return

	var channel_name := ReverbProtocol.personal_channel(_user_id)

	var request := _build_auth_request(channel_name)
	if request.is_empty():
		return  # 製品で認証 URL が https でない（送らない）

	print("[Reverb] チャンネル認証リクエスト送信")
	_auth.send_personal(channel_name, request, auth_post_sender, _on_auth_completed)


## チャンネル認証の POST の組み立て（送信はしない）。url は endpoint の auth_url、
## ヘッダーはアクセストークンの Bearer、本文は socket_id とチャンネル名。
## 認証 URL を TransportPolicy で検査し、製品で https 以外なら**空の辞書**を返す（2 つの送信点が送らない。
## ログは 1 回。URL・トークンは出さない）。
func _build_auth_request(channel_name: String) -> Dictionary:
	if not _passes_transport_policy(_endpoint.auth_url):
		return {}
	return {
		"url": _endpoint.auth_url,
		"headers": ReverbProtocol.auth_headers(_access_token),
		"body": ReverbProtocol.auth_body(_socket_id, channel_name),
	}


func _on_auth_completed(
	result: int, code: int, body: PackedByteArray, channel_name: String
) -> void:
	_auth.release_personal()

	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		push_warning("[Reverb] チャンネル認証失敗: result=%d code=%d" % [result, code])
		_reconnect.mark_subscribe_failed(_ws != null)
		return

	var parsed := ReverbProtocol.parse_auth_response(body)
	if parsed["error"] == ReverbProtocol.AUTH_ERROR_PARSE:
		push_warning("[Reverb] 認証レスポンスのパースに失敗しました")
		_reconnect.mark_subscribe_failed(_ws != null)
		return
	if parsed["error"] == ReverbProtocol.AUTH_ERROR_EMPTY:
		push_warning("[Reverb] 認証レスポンスの auth が空です")
		_reconnect.mark_subscribe_failed(_ws != null)
		return

	print("[Reverb] チャンネル認証成功。subscribe 送信")
	_subscribe_channel(channel_name, parsed["auth"])


func _subscribe_channel(channel_name: String, auth_str: String) -> void:
	if _ws == null:
		# 切断・stop() との競合（世代で捨てきれなかった分）。送る相手がいない
		push_warning("[Reverb] WebSocket が無いため購読を送れません")
		return
	_ws.send_text(ReverbProtocol.subscribe_message(channel_name, auth_str))


func _on_subscription_succeeded(_msg: Dictionary) -> void:
	_is_subscribed = true
	_reconnect.mark_subscribed()
	print("[Reverb] チャンネル購読成功")


func _send_pong() -> void:
	_ping_timer = 0.0  # タイムアウトタイマーをリセット
	_ws.send_text(ReverbProtocol.pong_message())
	print("[Reverb] Pong 送信")


func _on_notification_created(msg: Dictionary) -> void:
	# data フィールドは JSON 文字列の場合があるので二重デコードする。既定の題名は画面に出る文言なので
	# tr() 移行の対象（client_design.md 0 節 l・6 節 PR5）。ReverbProtocol は純関数のまま残す
	var default_title := TranslationServer.translate("notification.realtime.default_title")
	var fields := ReverbProtocol.notification_fields(ReverbProtocol.decode_data(msg), default_title)

	print("[Reverb] 通知受信")
	notification_arrived.emit(fields["title"], fields["body"], fields["type"])


# ギルドチャンネル認証完了時の処理
func _on_guild_auth_completed(
	result: int, code: int, body: PackedByteArray, channel_name: String, auth_http: HTTPRequest
) -> void:
	auth_http.queue_free()

	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		push_warning("[Reverb] ギルドチャンネル認証失敗: result=%d code=%d" % [result, code])
		return

	var parsed := ReverbProtocol.parse_auth_response(body)
	if parsed["error"] == ReverbProtocol.AUTH_ERROR_PARSE:
		push_warning("[Reverb] ギルドチャンネル認証レスポンスのパースに失敗しました")
		return
	if parsed["error"] == ReverbProtocol.AUTH_ERROR_EMPTY:
		push_warning("[Reverb] ギルドチャンネル認証レスポンスの auth が空です")
		return

	print("[Reverb] ギルドチャンネル認証成功。subscribe 送信")
	_subscribe_channel(channel_name, parsed["auth"])


# guild.notification イベントを受信したときの処理
func _handle_guild_notification(msg: Dictionary) -> void:
	var default_title := TranslationServer.translate("notification.realtime.default_guild_title")
	var fields := ReverbProtocol.notification_fields(ReverbProtocol.decode_data(msg), default_title)

	print("[Reverb] ギルド通知受信")
	guild_notification_arrived.emit(fields["title"], fields["body"], fields["type"])

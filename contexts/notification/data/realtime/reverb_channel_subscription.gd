## チャンネル認証の成功・失敗後の「購読」までの一連の処理（notification の data 層）。
##
## 目的: ReverbClient から、個人チャンネル・ギルドチャンネルの両方について、
##       認証の組み立て → 認証完了の解釈 → WebSocket への subscribe 送信 → 購読成功・ギルド通知の受信までを
##       切り出した部品（F1。reverb_client.gd を 400 行以下に保つため）。
## 責務の分担: 認証の POST の送信・応答待ち・世代の管理（世代が古い応答を捨てる）は ReverbChannelAuth。
##       どの URL・ヘッダー・本文で認証するか、応答をどう解釈し、いつ subscribe を送るかはこちら。
##       WebSocket の接続・切断・再接続の判断は ReverbClient・ReverbReconnect（ここは触らない）。
## 持つもの: 無し（状態は持たず、すべて host = ReverbClient のもの。_ws・_socket_id・_is_subscribed・
##       _user_id・_access_token・_endpoint・_auth・_reconnect は host 経由で読み書きする）
## 形: RefCounted。host への参照を持つ（ReverbChannelAuth と同じ形）。host を経由して呼ぶのは、
##     host（または host を継承したテストの偽物）が上書きしたメソッド（例: _subscribe_channel）を
##     正しく呼び分けるため（GdUnit4 のテストに ReverbClient を継承して _subscribe_channel を
##     記録に置き換える物があり、host 経由の呼び出しでその上書きを効かせる）。
class_name ReverbChannelSubscription
extends RefCounted

var _host: ReverbClient = null


func _init(host: ReverbClient) -> void:
	_host = host


## プライベートチャンネル（private-notification.<user_id>）の認証を送る。
## 呼び出し側のバグ（user_id 未設定。ApiConfig 等から必ず渡るはず）は push_error、
## タイミング次第（接続確立前で socket_id が届いていない）は push_warning で、どちらも送らずに続ける。
func authenticate_channel() -> void:
	if _host._user_id == "":
		push_error("[Reverb] プレイヤー ID が未設定のため認証できません")  # 呼び出し側のバグ
		return
	if _host._socket_id == "":
		push_warning("[Reverb] 接続の識別子が未設定のため認証できません")  # 接続確立前などタイミング次第
		return

	var channel_name := ReverbProtocol.personal_channel(_host._user_id)

	var request := build_auth_request(channel_name)
	if request.is_empty():
		return  # 製品で認証 URL が https でない（送らない）

	print("[Reverb] チャンネル認証リクエスト送信")
	_host._auth.send_personal(
		channel_name, request, _host.auth_post_sender, _host._on_auth_completed
	)


## チャンネル認証の POST の組み立て（送信はしない）。url は endpoint の auth_url、
## ヘッダーはアクセストークンの Bearer、本文は socket_id とチャンネル名。
## 認証 URL を TransportPolicy で検査し、製品で https 以外なら**空の辞書**を返す（2 つの送信点が送らない。
## ログは 1 回。URL・トークンは出さない）。
func build_auth_request(channel_name: String) -> Dictionary:
	if not _host._passes_transport_policy(_host._endpoint.auth_url):
		return {}
	return {
		"url": _host._endpoint.auth_url,
		"headers": ReverbProtocol.auth_headers(_host._access_token),
		"body": ReverbProtocol.auth_body(_host._socket_id, channel_name),
	}


## 個人チャンネルの認証応答を解釈する。失敗（code 不正・JSON 不正・auth 空）は SUBSCRIBE_FAILED の候補として
## ReverbReconnect に伝え、成功なら subscribe を送る。
func on_auth_completed(result: int, code: int, body: PackedByteArray, channel_name: String) -> void:
	_host._auth.release_personal()

	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		push_warning("[Reverb] チャンネル認証失敗: result=%d code=%d" % [result, code])
		_host._reconnect.mark_subscribe_failed(_host._ws != null)
		return

	var parsed := ReverbProtocol.parse_auth_response(body)
	if parsed["error"] == ReverbProtocol.AUTH_ERROR_PARSE:
		push_warning("[Reverb] 認証レスポンスのパースに失敗しました")
		_host._reconnect.mark_subscribe_failed(_host._ws != null)
		return
	if parsed["error"] == ReverbProtocol.AUTH_ERROR_EMPTY:
		push_warning("[Reverb] 認証レスポンスの auth が空です")
		_host._reconnect.mark_subscribe_failed(_host._ws != null)
		return

	print("[Reverb] チャンネル認証成功。subscribe 送信")
	_host._subscribe_channel(channel_name, parsed["auth"])


## 認証済みの auth で、WebSocket へ pusher:subscribe を送る（個人・ギルド共通）
func subscribe_channel(channel_name: String, auth_str: String) -> void:
	if _host._ws == null:
		# 切断・stop() との競合（世代で捨てきれなかった分）。送る相手がいない
		push_warning("[Reverb] WebSocket が無いため購読を送れません")
		return
	_host._ws.send_text(ReverbProtocol.subscribe_message(channel_name, auth_str))


## pusher_internal:subscription_succeeded を受けたときの処理（購読済みにし、SUBSCRIBE_FAILED を解く）
func on_subscription_succeeded(_msg: Dictionary) -> void:
	_host._is_subscribed = true
	_host._reconnect.mark_subscribed()
	print("[Reverb] チャンネル購読成功")


## ギルドに加入したときに呼び出す（presence-guild.{guild_id} を購読する）
func subscribe_guild(guild_id: int) -> void:
	if _host._socket_id == "" or _host._access_token == "":
		push_warning("[Reverb] 接続の識別子またはトークンが未設定のため guild チャンネル購読できません")
		return

	var channel_name := ReverbProtocol.guild_channel(guild_id)
	var request := build_auth_request(channel_name)
	if request.is_empty():
		return  # 製品で認証 URL が https でない（送らない）
	print("[Reverb] ギルドチャンネル認証リクエスト送信")

	# presence チャンネルも認証が必要なため HTTPRequest で auth を取得する
	_host._auth.send_guild(
		channel_name, request, _host.auth_post_sender, _host._on_guild_auth_completed
	)


## ギルドから脱退したときに呼び出す（presence-guild.{guild_id} の購読を解除する）
func unsubscribe_guild(guild_id: int) -> void:
	# 応答待ちの購読があれば、脱退後に届いて購読し直さないよう捨てる
	_host._auth.discard_guild(ReverbProtocol.guild_channel(guild_id))
	if _host._ws == null or _host._ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		push_warning("[Reverb] WebSocket 未接続のためギルドチャンネル購読解除できません")
		return

	var channel_name := ReverbProtocol.guild_channel(guild_id)
	_host._ws.send_text(ReverbProtocol.unsubscribe_message(channel_name))
	print("[Reverb] ギルドチャンネル購読解除")


## ギルドチャンネル認証完了時の処理。個人宛と違い、HTTPRequest 自体の解放は呼び出し側（ReverbChannelAuth の
## on_done）でなく、ここで受け取った auth_http を直接 queue_free する（既存の形のまま。変えない）
func on_guild_auth_completed(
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
	_host._subscribe_channel(channel_name, parsed["auth"])


## guild.notification イベントを受信したときの処理
func handle_guild_notification(msg: Dictionary) -> void:
	var default_title := TranslationServer.translate("notification.realtime.default_guild_title")
	var fields := ReverbProtocol.notification_fields(ReverbProtocol.decode_data(msg), default_title)

	print("[Reverb] ギルド通知受信")
	_host.guild_notification_arrived.emit(fields["title"], fields["body"], fields["type"])

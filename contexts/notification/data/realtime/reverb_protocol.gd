## Pusher プロトコルのメッセージの解析と組み立て（状態なしの純関数。ReverbClient から切り出した）。
##
## 目的: ReverbClient の接続・再接続・認証の流れから、JSON の読み書きだけを分ける。送信（send_text）・
##       ログ（print / push_*）・状態の更新は ReverbClient に残す。ここは例外を投げず、失敗は戻り値で返す
##       （警告を出すのは呼び出し側）。
class_name ReverbProtocol
extends RefCounted

const EVENT_CONNECTION_ESTABLISHED := "pusher:connection_established"
const EVENT_SUBSCRIPTION_SUCCEEDED := "pusher_internal:subscription_succeeded"
const EVENT_PING := "pusher:ping"
const EVENT_NOTIFICATION_CREATED := "notification.created"
const EVENT_GUILD_NOTIFICATION := "guild.notification"

## ログに名前を出してよいイベント（ReverbClient._handle_message が扱うもの）
const KNOWN_EVENTS: Array[String] = [
	EVENT_CONNECTION_ESTABLISHED,
	EVENT_SUBSCRIPTION_SUCCEEDED,
	EVENT_PING,
	EVENT_NOTIFICATION_CREATED,
	EVENT_GUILD_NOTIFICATION,
]

## 認証応答の解析結果の error（空は成功）
const AUTH_ERROR_NONE := ""
const AUTH_ERROR_PARSE := "parse"  ## JSON として読めない（辞書でもない）
const AUTH_ERROR_EMPTY := "empty"  ## auth が無い・空


## 受信した 1 メッセージを読む。JSON でない・辞書でないなら null（呼び出し側が警告を出す）。
static func parse_message(raw: String) -> Variant:
	var msg: Variant = JSON.parse_string(raw)
	if msg is Dictionary:
		return msg
	return null


## msg の event 名。無ければ空文字
static func event_of(msg: Dictionary) -> Variant:
	return msg.get("event", "")


## ログに名前を出してよいイベントか
static func is_known_event(event: Variant) -> bool:
	return event in KNOWN_EVENTS


## msg の data を辞書にする。data は JSON 文字列のことも辞書のこともある（二重デコード）。
## 読めない・欠落・辞書以外なら空の辞書
static func decode_data(msg: Dictionary) -> Dictionary:
	var data_raw: Variant = msg.get("data", "")
	if typeof(data_raw) == TYPE_STRING:
		var parsed: Variant = JSON.parse_string(data_raw)
		if parsed is Dictionary:
			return parsed
	elif typeof(data_raw) == TYPE_DICTIONARY:
		return data_raw
	return {}


## 通知の data から {title, body, type} を取り出す。title が無いときは default_title、type は文字列にする
static func notification_fields(data: Dictionary, default_title: String) -> Dictionary:
	return {
		"title": data.get("title", default_title),
		"body": data.get("body", ""),
		"type": str(data.get("type", "")),
	}


## チャンネル認証の応答本文を読む。戻り値は {"error": AUTH_ERROR_*, "auth": Variant}（error が空なら成功）
static func parse_auth_response(body: PackedByteArray) -> Dictionary:
	var res: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not res is Dictionary:
		return {"error": AUTH_ERROR_PARSE, "auth": ""}
	var auth: Variant = res.get("auth", "")
	if auth == "":
		return {"error": AUTH_ERROR_EMPTY, "auth": ""}
	return {"error": AUTH_ERROR_NONE, "auth": auth}


static func personal_channel(user_id: String) -> String:
	return "private-notification." + user_id


static func guild_channel(guild_id: int) -> String:
	return "presence-guild." + str(guild_id)


## チャンネル認証の POST のヘッダー（アクセストークンの Bearer）
static func auth_headers(access_token: String) -> PackedStringArray:
	return PackedStringArray(
		[
			"Content-Type: application/json",
			"Accept: application/json",
			"Authorization: Bearer " + access_token
		]
	)


## チャンネル認証の POST の本文
static func auth_body(socket_id: String, channel_name: String) -> String:
	return JSON.stringify({"socket_id": socket_id, "channel_name": channel_name})


static func subscribe_message(channel_name: String, auth: Variant) -> String:
	return JSON.stringify(
		{"event": "pusher:subscribe", "data": {"channel": channel_name, "auth": auth}}
	)


static func unsubscribe_message(channel_name: String) -> String:
	return JSON.stringify({"event": "pusher:unsubscribe", "data": {"channel": channel_name}})


static func pong_message() -> String:
	return JSON.stringify({"event": "pusher:pong", "data": {}})

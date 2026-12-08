## Reverb のチャンネル認証（POST /broadcasting/auth）の送信と、応答待ちの世代管理（notification の data 層）。
##
## 目的: ReverbClient から、認証の HTTPRequest の生成・送信・破棄と「旧い応答を捨てる」仕組み（世代）を切り出した部品。
##       個人宛（1 つ）とギルド宛（チャンネルごと）の 2 系統で、同じ作りの closure と後始末を共有する。
## 持つもの: 接続の世代 epoch、応答待ちの個人宛 HTTPRequest personal_http、ギルド宛 guild_https（チャンネル名 → HTTPRequest）
## 持たないもの: 認証の URL・ヘッダー・本文の組み立てと通信の安全の検査（呼び出し側が request で渡す）、応答の解釈
##       （成功・失敗・警告・購読・HaltReason の遷移。応答が現行なら、呼び出し側の Callable へ生の結果を渡すだけ）
## 形: RefCounted。HTTPRequest は host（ReverbClient）の子として add_child する（Node 自身は持たない）。
##     queue_free は次のフレームまで Node を残すため、同じフレームに届く応答も epoch と保持中の HTTPRequest との
##     一致で捨てる（discard_pending が epoch を進める）。
class_name ReverbChannelAuth
extends RefCounted

## 接続の世代。discard_pending() で進める。POST を送った時点の世代を応答の closure が持ち、
## 応答が届いたときに世代が違えば（旧い接続への応答）通知せず捨てる
var epoch: int = 0

## 応答待ちの個人宛の HTTPRequest（無ければ null）
var personal_http: HTTPRequest = null

## 応答待ちのギルド宛の HTTPRequest（チャンネル名 → HTTPRequest）
var guild_https: Dictionary = {}

var _host: Node = null


func _init(host: Node) -> void:
	_host = host


## 個人宛の認証を送る。前の応答待ちは捨てて置き換える。
## sender は (http, url, headers, body) -> int。on_done は (result, code, body, channel_name) で、
## 現行の応答のときだけ呼ぶ（このとき personal_http は保持したまま。後始末は on_done 側で release_personal）
func send_personal(
	channel_name: String, request: Dictionary, sender: Callable, on_done: Callable
) -> void:
	if personal_http != null:
		personal_http.queue_free()
	var http := HTTPRequest.new()
	personal_http = http
	_host.add_child(http)
	var sent_epoch := epoch
	http.request_completed.connect(
		func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
			# 旧い接続・stop() のあとに届いた応答は捨てる（新しい接続の personal_http も触らない）
			if sent_epoch != epoch or personal_http != http:
				http.queue_free()
				return
			on_done.call(result, code, body, channel_name)
	)
	_post(http, request, sender)


## ギルド宛の認証を送る。同じチャンネルの応答待ちは新しい方に置き換える。
## on_done は (result, code, body, channel_name, http) で、現行の応答のときだけ呼ぶ
## （guild_https から外したうえで。http の解放は on_done 側）
func send_guild(
	channel_name: String, request: Dictionary, sender: Callable, on_done: Callable
) -> void:
	if guild_https.has(channel_name):
		guild_https[channel_name].queue_free()
	var http := HTTPRequest.new()
	_host.add_child(http)
	guild_https[channel_name] = http
	var sent_epoch := epoch
	http.request_completed.connect(
		func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
			# 旧い接続・stop()・脱退のあとに届いた応答は捨てる
			if sent_epoch != epoch or guild_https.get(channel_name) != http:
				http.queue_free()
				return
			guild_https.erase(channel_name)
			on_done.call(result, code, body, channel_name, http)
	)
	_post(http, request, sender)


## 個人宛の応答待ちを解放して空にする（応答の処理が終わったとき）
func release_personal() -> void:
	if personal_http != null:
		personal_http.queue_free()
		personal_http = null


## そのチャンネルのギルド宛の応答待ちを捨てる（脱退）。無ければ何もしない
func discard_guild(channel_name: String) -> void:
	if guild_https.has(channel_name):
		guild_https[channel_name].queue_free()
		guild_https.erase(channel_name)


## 応答待ちの認証（個人・ギルド）を、旧い接続のものとして捨てる。世代を進めるので、同じフレームに届いて
## closure が走る応答も捨てられる
func discard_pending() -> void:
	epoch += 1
	release_personal()
	for http: HTTPRequest in guild_https.values():
		http.queue_free()
	guild_https.clear()


func _post(http: HTTPRequest, request: Dictionary, sender: Callable) -> void:
	var url: String = request["url"]
	var headers: PackedStringArray = request["headers"]
	var body: String = request["body"]
	sender.call(http, url, headers, body)

## ホームを最初に開いたとき、未読の点のために通知の未読数を 1 回だけ取る UseCase
## （ホームが呼ぶ公開 UseCase。POST /notification/list の only_unread: true。client_design.md 5-2）。
##
## 流れ（handle。呼び出し側は await しない）:
##   1. has_fetched が真、または is_fetching が真なら何もせず返る（二重送信しない）
##   2. is_fetching を立て、世代を控えて list(true) を呼ぶ（一覧は捨て、unread_count だけ使う）
##   3. 世代が違えば（セッション切れで clear() 済み）何も書かず返る（badge_updated も出さない）
##   4. is_fetching を戻す。失敗なら黙って捨てる（has_fetched を立てず、badge_updated も出さない。次に再び試す）
##   5. unread_count が読めたとき: has_fetched が既に真（画面の応答が先に着いた）なら応答を捨てる。
##      偽なら、受信の印があれば max(応答, 1) にして印を下ろし、メモリに入れて has_fetched を立てる
##   6. 書いた・捨てたのどちらでも badge_updated を出す（通信中にホームが作り直されても、その時点の
##      ホームが点を付け直せる）
class_name EnsureNotificationBadgeUseCase
extends RefCounted

## Ensure の通信が終わり、メモリを更新した・捨てたとき（失敗・世代違いでは出さない）
signal badge_updated

var _api: NotificationRepository
var _unread: NotificationUnreadRepository


func _init(api: NotificationRepository, unread: NotificationUnreadRepository) -> void:
	_api = api
	_unread = unread


func handle() -> void:
	if _unread.has_fetched() or _unread.is_fetching():
		return
	_unread.set_is_fetching(true)
	var generation := _unread.generation()
	var result := await _api.list(true)
	# clear() が走った（セッション切れ）。状態はすでに初期化済みなので触らない
	if generation != _unread.generation():
		return
	_unread.set_is_fetching(false)
	if not result.ok or result.unread_count < 0:
		return
	if not _unread.has_fetched():
		var count := result.unread_count
		if _unread.received_hint():
			count = maxi(count, 1)
			_unread.set_received_hint(false)
		_unread.set_unread_count(count)
		_unread.set_has_fetched(true)
	badge_updated.emit()

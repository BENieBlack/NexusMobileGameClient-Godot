## 通知の未読の状態（メモリのみ）の契約（client_design.md 4-4・5 節）。
##
## 目的: ホームの点（HasUnreadNotificationUseCase）・login のあと 1 回の取得（Ensure）・画面の応答・
##       トーストの受信が、同じ状態を読み書きする。永続化しない（既読の正はサーバー）。
## 状態:
##   unread_count   -1 = 分からない（既定）。list・read・read_all の成功のたびに応答の値で置き換える
##   has_fetched    login のあと 1 回でも list が成功したか
##   is_fetching    Ensure が通信中か（二重送信しない）
##   generation     clear() のたびに +1（古いセッションの応答を捨てる印）
##   received_hint  トーストを先に受けた印（Ensure が max(応答, 1) にして下ろす）
## 実装: contexts/notification/data/repositories/local_notification_unread_repository.gd。
class_name NotificationUnreadRepository
extends RefCounted


func unread_count() -> int:
	push_error("未実装: NotificationUnreadRepository.unread_count")
	return -1


func set_unread_count(_value: int) -> void:
	push_error("未実装: NotificationUnreadRepository.set_unread_count")


func has_fetched() -> bool:
	push_error("未実装: NotificationUnreadRepository.has_fetched")
	return false


func set_has_fetched(_value: bool) -> void:
	push_error("未実装: NotificationUnreadRepository.set_has_fetched")


func is_fetching() -> bool:
	push_error("未実装: NotificationUnreadRepository.is_fetching")
	return false


func set_is_fetching(_value: bool) -> void:
	push_error("未実装: NotificationUnreadRepository.set_is_fetching")


func generation() -> int:
	push_error("未実装: NotificationUnreadRepository.generation")
	return 0


func received_hint() -> bool:
	push_error("未実装: NotificationUnreadRepository.received_hint")
	return false


func set_received_hint(_value: bool) -> void:
	push_error("未実装: NotificationUnreadRepository.set_received_hint")


## 状態をすべて初期値に戻し、generation を +1 する（セッション切れのとき）。
func clear() -> void:
	push_error("未実装: NotificationUnreadRepository.clear")

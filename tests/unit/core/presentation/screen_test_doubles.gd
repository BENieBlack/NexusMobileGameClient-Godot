## 画面（presenter）のテスト用の偽物。遷移先（SceneRouter）・通知（Toast）・リアルタイム通知の開始の代わりをする。
##
## 目的: presenter のテストでオートロードの SceneRouter を呼ぶと、テスト中に本当にシーンが切り替わって
##       しまう。呼ばれた遷移・通知を記録するだけの偽物を setup() に渡して、画面の状態遷移だけを検証する。
## 使い方: var router := ScreenTestDoubles.FakeRouter.new() を presenter.setup(...) に渡し、
##       router.calls（"agreement" など）を検証する。
class_name ScreenTestDoubles
extends RefCounted


## SceneRouter の偽物。goto_* が呼ばれた順に、行き先の名前を calls に積む。
class FakeRouter:
	extends RefCounted
	var calls: Array[String] = []

	func goto_title() -> void:
		calls.append("title")

	func goto_agreement() -> void:
		calls.append("agreement")

	func goto_login_bonus() -> void:
		calls.append("login_bonus")

	func goto_login_bonus_from_home() -> void:
		calls.append("login_bonus_from_home")

	func goto_home() -> void:
		calls.append("home")

	func goto_mailbox() -> void:
		calls.append("mailbox")

	func goto_information() -> void:
		calls.append("information")

	func goto_notification() -> void:
		calls.append("notification")

	func goto_settings() -> void:
		calls.append("settings")

	func goto_gacha() -> void:
		calls.append("gacha")


## Toast の偽物。show_toast の本文を記録する。
class FakeToast:
	extends RefCounted
	var toasts: Array[String] = []
	var bodies: Array[String] = []

	func show_toast(title: String, body: String, _type: String = "") -> void:
		toasts.append(title)
		bodies.append(body)


## StartRealtimeUseCase の偽物。handle の呼び出し回数だけ記録する（通信はしない）。
## 渡す ID・トークンは StartRealtimeUseCase の単体テストで確かめる。
class FakeStartRealtime:
	extends StartRealtimeUseCase
	var calls: int = 0

	func _init() -> void:
		super(null, null, null)

	func handle() -> void:
		calls += 1

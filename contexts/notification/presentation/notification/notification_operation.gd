## 通知画面の既読の操作（read・read_all）の実行と、失敗後の再送のための保持。
##
## 目的: notification_presenter.gd から、{種類, id, 冪等キー} の保持と UseCase の呼び分けを切り出した。
##       画面の表示・通信中のゲートは決めない（presenter 側）。キーの寿命は「ひとつの操作」（client_design.md 4-2・5）。
class_name NotificationOperation
extends RefCounted

## 操作の種類
const OP_READ := "read"
const OP_READ_ALL := "read_all"

var _read: ReadNotificationUseCase
var _read_all: ReadAllNotificationsUseCase
## 失敗した（または通信中の）操作。{kind, id, key}。無ければ空
var _pending: Dictionary = {}


func _init(read: ReadNotificationUseCase, read_all: ReadAllNotificationsUseCase) -> void:
	_read = read
	_read_all = read_all


func has_pending() -> bool:
	return not _pending.is_empty()


func kind() -> String:
	return _pending.get("kind", "")


func key() -> String:
	return _pending.get("key", "")


func id() -> int:
	return _pending.get("id", 0)


## 新しい操作を始める（前の操作と冪等キーは捨てる）。
func begin(op_kind: String, op_id: int) -> void:
	_pending = {"kind": op_kind, "id": op_id, "key": IdempotencyKey.generate()}


## 再送の準備。再利用できない失敗なら新しいキーにする（できるなら同じキー）。
func prepare_retry(error_kind: AppError.Kind) -> void:
	if not IdempotencyKey.can_reuse(error_kind):
		_pending["key"] = IdempotencyKey.generate()


## 成功した操作を捨てる。
func clear() -> void:
	_pending = {}


## 保持している操作を送る。戻りは {error: AppError（成功なら null）, unread_count: int（-1 = 分からない）}。
func execute() -> Dictionary:
	var key: String = _pending["key"]
	if _pending["kind"] == OP_READ:
		var result := await _read.handle(_pending["id"], key)
		return {"error": result.error, "unread_count": result.unread_count}
	var result := await _read_all.handle(key)
	return {"error": result.error, "unread_count": result.unread_count}

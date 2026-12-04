## メールのロック・解除の UseCase（POST /mailbox/lock。client_design.md 4-1）。
##
## 流れ: MailboxRepository.lock(trx_mailbox_id, is_locked, 冪等キー)。成否の Result をそのまま返す。
## ロックは受け取り・既読・表示に影響しない（F13）。20004（削除済み）などは呼び出し側が error_code で分類する。
class_name LockMailUseCase
extends RefCounted

var _repository: MailboxRepository


func _init(repository: MailboxRepository) -> void:
	_repository = repository


func handle(trx_mailbox_id: int, is_locked: bool, idempotency_key: String) -> Result:
	return await _repository.lock(trx_mailbox_id, is_locked, idempotency_key)

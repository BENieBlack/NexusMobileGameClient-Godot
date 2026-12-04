## メールを既読にする UseCase（POST /mailbox/open。client_design.md 4-1・5-2）。
##
## 流れ: MailboxRepository.open(trx_mailbox_id, 冪等キー)。応答の中身は使わず、成否の Result をそのまま返す。
## 冪等キーは presenter が持つ（メールごと。4-2）。
class_name OpenMailUseCase
extends RefCounted

var _repository: MailboxRepository


func _init(repository: MailboxRepository) -> void:
	_repository = repository


func handle(trx_mailbox_id: int, idempotency_key: String) -> Result:
	return await _repository.open(trx_mailbox_id, idempotency_key)

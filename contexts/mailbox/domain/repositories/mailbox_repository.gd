## メールボックス API 5 本の契約（architecture.md 7 節）。
##
## 目的: UseCase が通信の実装を知らずに、テストでは偽物に差し替えられるようにする。
## 実装: contexts/mailbox/data/repositories/mailbox_api_repository.gd。
## 失敗は例外にせず、結果の error（AppError）で返す。
## 冪等キー: list だけ付けない（同じキーの応答が 24 時間再生され、古い一覧が返るため）。
##   open・receive・receive_all・lock は必ず付ける（空にしない）。同じキーで再送してよいのは応答が届かなかったとき
##   （通信断・409・503 など）だけ。業務エラー（299）の後は新しいキー（キーの持ち主は presenter。4-2）。
class_name MailboxRepository
extends RefCounted


## POST /mailbox/list。filter の有効な条件だけを送る。冪等キーなし。
func fetch_list(_filter: MailFilter) -> FetchMailListResult:
	push_error("未実装: MailboxRepository.fetch_list")
	return null


## POST /mailbox/open（本文 trx_mailbox_id）。応答の中身は使わない（成否だけ）。
func open(_trx_mailbox_id: int, _idempotency_key: String) -> Result:
	push_error("未実装: MailboxRepository.open")
	return null


## POST /mailbox/receive（本文 trx_mailbox_id）。contents・updated_resources を持つ結果を返す。
## views は UseCase が作る。
func receive(_trx_mailbox_id: int, _idempotency_key: String) -> ReceiveMailResult:
	push_error("未実装: MailboxRepository.receive")
	return null


## POST /mailbox/receive_all。trx_mailbox_ids は送らない（N5）。category は空でなければ送る。
func receive_all(_category: String, _idempotency_key: String) -> ReceiveAllMailResult:
	push_error("未実装: MailboxRepository.receive_all")
	return null


## POST /mailbox/lock（本文 trx_mailbox_id・is_locked）。応答の中身は使わない（成否だけ）。
func lock(_trx_mailbox_id: int, _is_locked: bool, _idempotency_key: String) -> Result:
	push_error("未実装: MailboxRepository.lock")
	return null

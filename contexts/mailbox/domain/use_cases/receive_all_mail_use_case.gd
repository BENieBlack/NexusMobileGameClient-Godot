## 一括受け取りの UseCase（POST /mailbox/receive_all。client_design.md 4-1・5-5）。
##
## 流れ（handle）:
##   1. MailboxRepository.receive_all(category, 冪等キー)。trx_mailbox_ids は送らない（N5）。
##      category は画面のタブがカテゴリのときだけ渡す（空ならすべて）。優先度・未読・ロックの絞り込みは送らない
##   2. 失敗なら何も反映せず返す（受け取るものが無いときは 20001。文は呼び出し側）
##   3. 成功なら updated_resources を ApplyUpdatedResourcesUseCase で反映する
##   4. 応答の delivery_content_list を表示用の値にして views に入れる（合算前。合算は表示側）。
##      ラベルは mails（受け取り直前の一覧）から引く
## 受け取れない種別を含むメールはサーバーが対象から外す（MB-U1）。外した数（skipped_count）は使わない。
## 冪等キーは presenter が持つ（1 回の操作ごと）。
class_name ReceiveAllMailUseCase
extends RefCounted

var _repository: MailboxRepository
var _apply_updated_resources: ApplyUpdatedResourcesUseCase
var _view_builder: MailContentViewBuilder


func _init(
	repository: MailboxRepository,
	apply_updated_resources: ApplyUpdatedResourcesUseCase,
	view_builder: MailContentViewBuilder
) -> void:
	_repository = repository
	_apply_updated_resources = apply_updated_resources
	_view_builder = view_builder


func handle(
	category: String, idempotency_key: String, mails: Array[MailItem] = []
) -> ReceiveAllMailResult:
	var result := await _repository.receive_all(category, idempotency_key)
	if not result.ok:
		return result
	_apply_updated_resources.handle(result.updated_resources)
	result.views = _view_builder.build_views(
		result.contents, MailContentViewBuilder.label_table_of(mails)
	)
	return result

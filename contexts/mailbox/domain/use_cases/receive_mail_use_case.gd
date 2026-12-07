## メール 1 通の受け取りの UseCase（open → receive → 所持データへ反映 → 表示用の値。client_design.md 5-3）。
##
## 流れ（handle）:
##   1. mail.is_unread なら OpenMailUseCase（open_key）。失敗なら receive に進まず返す（failed_step = OPEN。
##      「既読だけ失敗して受け取りだけ成功」の半端な状態を作らない。5-2）
##   2. MailboxRepository.receive(trx_mailbox_id, receive_key)。失敗なら何も反映せず返す（failed_step = RECEIVE）
##   3. 成功なら updated_resources を ApplyUpdatedResourcesUseCase（player の公開 UseCase）で反映する（5-5）
##   4. 応答の添付を MailContentViewBuilder で表示用の値（名前・絵・数量）にして views に入れて返す。
##      ラベルは mail 自身の添付から引く（受け取り結果の応答にはラベルが無い）
## 冪等キー: open と receive は別々のキー（presenter が持つ。失敗した段階の方だけ can_reuse で扱う。4-2）。
## 失敗は例外にせず、結果の ok・error・failed_step で返す。
class_name ReceiveMailUseCase
extends RefCounted

var _repository: MailboxRepository
var _open_mail: OpenMailUseCase
var _apply_updated_resources: ApplyUpdatedResourcesUseCase
var _view_builder: MailContentViewBuilder


func _init(
	repository: MailboxRepository,
	open_mail: OpenMailUseCase,
	apply_updated_resources: ApplyUpdatedResourcesUseCase,
	view_builder: MailContentViewBuilder
) -> void:
	_repository = repository
	_open_mail = open_mail
	_apply_updated_resources = apply_updated_resources
	_view_builder = view_builder


func handle(mail: MailItem, open_key: String, receive_key: String) -> ReceiveMailResult:
	# --- 1. 未読なら先に open（失敗したら受け取りに進まない）---
	if mail.is_unread:
		var opened := await _open_mail.handle(mail.trx_mailbox_id, open_key)
		if not opened.ok:
			return ReceiveMailResult.new(
				opened.error, [], UpdatedResources.new(), ReceiveMailResult.FailedStep.OPEN
			)

	# --- 2. receive ---
	var result := await _repository.receive(mail.trx_mailbox_id, receive_key)
	if not result.ok:
		result.failed_step = ReceiveMailResult.FailedStep.RECEIVE
		return result

	# --- 3. 所持データへの反映（結果を出す前。失敗したときは何も反映しない）---
	_apply_updated_resources.handle(result.updated_resources)

	# --- 4. 表示用の値 ---
	var mails: Array[MailItem] = [mail]
	result.views = _view_builder.build_views(
		result.contents, MailContentViewBuilder.label_table_of(mails)
	)
	return result

## mailbox の組み立て（player の公開 UseCase と master_data の MstItemRepository だけを使う。client_design.md 2-4）。
class_name MailboxModule
extends RefCounted

var _mail_content_view_builder: MailContentViewBuilder
var _fetch_mail_list_use_case: FetchMailListUseCase
var _open_mail_use_case: OpenMailUseCase
var _receive_mail_use_case: ReceiveMailUseCase
var _receive_all_mail_use_case: ReceiveAllMailUseCase
var _lock_mail_use_case: LockMailUseCase


func build(shared: ModuleShared) -> void:
	var apply_updated_resources := shared.player.apply_updated_resources_use_case()
	var mailbox_repository := MailboxApiRepository.new(shared.api_client)
	_mail_content_view_builder = MailContentViewBuilder.new(
		shared.master_data.mst_item_repository()
	)
	_fetch_mail_list_use_case = FetchMailListUseCase.new(mailbox_repository)
	_open_mail_use_case = OpenMailUseCase.new(mailbox_repository)
	_receive_mail_use_case = ReceiveMailUseCase.new(
		mailbox_repository, _open_mail_use_case, apply_updated_resources, _mail_content_view_builder
	)
	_receive_all_mail_use_case = ReceiveAllMailUseCase.new(
		mailbox_repository, apply_updated_resources, _mail_content_view_builder
	)
	_lock_mail_use_case = LockMailUseCase.new(mailbox_repository)


func fetch_mail_list_use_case() -> FetchMailListUseCase:
	return _fetch_mail_list_use_case


func open_mail_use_case() -> OpenMailUseCase:
	return _open_mail_use_case


func receive_mail_use_case() -> ReceiveMailUseCase:
	return _receive_mail_use_case


func receive_all_mail_use_case() -> ReceiveAllMailUseCase:
	return _receive_all_mail_use_case


func lock_mail_use_case() -> LockMailUseCase:
	return _lock_mail_use_case


## 添付の表示名・絵の引き（メール画面の一覧・詳細・結果。mst_item を表示のたびに引く）。
func mail_content_view_builder() -> MailContentViewBuilder:
	return _mail_content_view_builder

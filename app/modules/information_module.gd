## information の組み立て（お知らせ。端末の既読は起動時にファイルから読む。client_design.md 2-4）。
##
## 注意: login が公開 UseCase（ApplyLoginInformationUseCase）を呼ぶので、login より前に作る。
class_name InformationModule
extends RefCounted

var _information_repository: InformationRepository
var _information_read_repository: InformationReadRepository
var _apply_login_information_use_case: ApplyLoginInformationUseCase
var _fetch_information_list_use_case: FetchInformationListUseCase
var _get_information_list_use_case: GetInformationListUseCase
var _has_unread_information_use_case: HasUnreadInformationUseCase
var _fetch_information_body_use_case: FetchInformationBodyUseCase
var _mark_information_read_use_case: MarkInformationReadUseCase


func build(shared: ModuleShared) -> void:
	_information_repository = LocalInformationRepository.new()
	_information_read_repository = LocalInformationReadRepository.new(shared.root)
	_apply_login_information_use_case = ApplyLoginInformationUseCase.new(
		_information_repository, _information_read_repository
	)
	_fetch_information_list_use_case = FetchInformationListUseCase.new(
		InformationListApiRepository.new(shared.api_client),
		_information_repository,
		_information_read_repository
	)
	_get_information_list_use_case = GetInformationListUseCase.new(
		_information_repository, _information_read_repository
	)
	_has_unread_information_use_case = HasUnreadInformationUseCase.new(
		_information_repository, _information_read_repository
	)
	_fetch_information_body_use_case = FetchInformationBodyUseCase.new(
		InformationBodyHttpRepository.new(shared.api_client)
	)
	_mark_information_read_use_case = MarkInformationReadUseCase.new(_information_read_repository)


## セッションが無効になった。お知らせの一覧（メモリ）を空にする。端末の既読（ファイル）は消さない。
func clear_session() -> void:
	_information_repository.clear()


## login の応答の information_list をメモリに置く（login の UseCase が呼ぶ。SysInformation の配列を渡す）。
func apply_login_information_use_case() -> ApplyLoginInformationUseCase:
	return _apply_login_information_use_case


## POST /information/list で一覧を取り直す（冪等キーなし）。
func fetch_information_list_use_case() -> FetchInformationListUseCase:
	return _fetch_information_list_use_case


## メモリの一覧と端末の既読から、画面が使う一覧（未読つき）を作る。
func get_information_list_use_case() -> GetInformationListUseCase:
	return _get_information_list_use_case


## 未読のお知らせがあるか（ホームのバッジ。通信しない）。
func has_unread_information_use_case() -> HasUnreadInformationUseCase:
	return _has_unread_information_use_case


## お知らせの本文（HTML）の取得。
func fetch_information_body_use_case() -> FetchInformationBodyUseCase:
	return _fetch_information_body_use_case


## お知らせを既読にする（端末のファイルに保存）。
func mark_information_read_use_case() -> MarkInformationReadUseCase:
	return _mark_information_read_use_case


## 端末の既読（お知らせ）の窓口（e2e が retain_only([]) で空にする。製品の画面は使わない）。
func debug_information_read_repository() -> InformationReadRepository:
	return _information_read_repository

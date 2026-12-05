## お知らせ一覧を取り直す UseCase（POST /information/list。client_design.md 4-2）。
##
## 流れ（handle）:
##   1. InformationListRepository.fetch_list（冪等キーなし。本文は {}）
##   2. 失敗なら error をそのまま返し、メモリも既読も変えない（画面は一覧を残して帯を出す）
##   3. 成功ならメモリを応答で置き換える（0 件でも置き換える。公開が終わった結果かもしれない）
##   4. 応答が 1 件以上のときだけ、既読から一覧に無い ID を捨てる（5-3）
class_name FetchInformationListUseCase
extends RefCounted

var _list_repository: InformationListRepository
var _repository: InformationRepository
var _read_repository: InformationReadRepository


func _init(
	list_repository: InformationListRepository,
	repository: InformationRepository,
	read_repository: InformationReadRepository
) -> void:
	_list_repository = list_repository
	_repository = repository
	_read_repository = read_repository


func handle() -> FetchInformationListResult:
	var result := await _list_repository.fetch_list()
	if not result.ok:
		return result
	_repository.replace(result.items)
	_retain_read(result.items)
	return result


## 置き換えた一覧が 1 件以上のときだけ、既読から一覧に無い ID を捨てる（5-3）。
## 0 件の応答では捨てない（サーバーの一時的な不具合で空が返ったとき、既読を全部失わないため）。
func _retain_read(items: Array[InformationItem]) -> void:
	if items.is_empty():
		return
	var ids: Array[int] = []
	for item in items:
		ids.append(item.id)
	_read_repository.retain_only(ids)

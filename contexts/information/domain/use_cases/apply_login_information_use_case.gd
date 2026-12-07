## login の応答の information_list をメモリに置く UseCase（login が呼ぶ公開 UseCase。client_design.md 3-4・4-2）。
##
## 目的: login の応答の information_list（SysInformation の配列。core/domain/models。LoginResponse が
##       SysInformation.parse_list で作る）を受けて、メモリに置く。型は core にあるので login も information も参照できる。
## 流れ（handle）:
##   1. メモリの一覧を置き換える（空でも置き換える。古い一覧を残さない）
##   2. 一覧が 1 件以上のときだけ、端末の既読から一覧に無い ID を捨てる（0 件の応答で既読を全部失わないため。5-3）
## login が失敗したときは呼ばれない（LoginUseCase が成功したときだけ呼ぶ）。
class_name ApplyLoginInformationUseCase
extends RefCounted

var _repository: InformationRepository
var _read_repository: InformationReadRepository


func _init(repository: InformationRepository, read_repository: InformationReadRepository) -> void:
	_repository = repository
	_read_repository = read_repository


func handle(items: Array[SysInformation]) -> void:
	_repository.replace(items)
	_retain_read(items)


## 置き換えた一覧が 1 件以上のときだけ、既読から一覧に無い ID を捨てる（5-3）。
## 0 件の応答では捨てない（サーバーの一時的な不具合で空が返ったとき、既読を全部失わないため）。
func _retain_read(items: Array[SysInformation]) -> void:
	if items.is_empty():
		return
	var ids: Array[int] = []
	for item in items:
		ids.append(item.id)
	_read_repository.retain_only(ids)

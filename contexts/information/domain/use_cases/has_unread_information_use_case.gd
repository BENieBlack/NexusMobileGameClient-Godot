## 未読のお知らせがあるか（ホームのバッジが呼ぶ公開 UseCase。通信しない。数は返さない）。
##
## 一覧（メモリ）のどれかが端末の既読に無ければ true。一覧が空なら false。
class_name HasUnreadInformationUseCase
extends RefCounted

var _repository: InformationRepository
var _read_repository: InformationReadRepository


func _init(repository: InformationRepository, read_repository: InformationReadRepository) -> void:
	_repository = repository
	_read_repository = read_repository


func handle() -> bool:
	for item in _repository.list():
		if not _read_repository.is_read(item.id):
			return true
	return false

## メモリの一覧と端末の既読から、画面が使う InformationEntry の配列を作る UseCase（通信しない）。
##
## 未読 = 一覧に在り、端末の既読に無い ID（5-4）。順序はサーバーの順のまま（並べ替えない）。
class_name GetInformationListUseCase
extends RefCounted

var _repository: InformationRepository
var _read_repository: InformationReadRepository


func _init(repository: InformationRepository, read_repository: InformationReadRepository) -> void:
	_repository = repository
	_read_repository = read_repository


func handle() -> Array[InformationEntry]:
	var entries: Array[InformationEntry] = []
	for item in _repository.list():
		entries.append(InformationEntry.new(item, not _read_repository.is_read(item.id)))
	return entries

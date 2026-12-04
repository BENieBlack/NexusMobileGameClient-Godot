## メール一覧を取る UseCase（POST /mailbox/list。client_design.md 4-1）。
##
## 流れ: MailboxRepository.fetch_list(filter)。冪等キーは付けない（list 系の規約）。
## 一覧は保持しない（開くたびに取り直す。キャッシュしない。画面が持つ）。失敗は結果の error でそのまま返す。
class_name FetchMailListUseCase
extends RefCounted

var _repository: MailboxRepository


func _init(repository: MailboxRepository) -> void:
	_repository = repository


## filter が null のときは条件なし（{}）として送る。
func handle(filter: MailFilter = null) -> FetchMailListResult:
	var condition := filter if filter != null else MailFilter.new()
	return await _repository.fetch_list(condition)

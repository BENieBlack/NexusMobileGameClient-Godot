## お知らせを既読にする UseCase。本文が表示できたときに画面が呼ぶ（5-2）。
##
## 一覧に無い ID でも害は無い（次の整理で捨てられる）。既読の取り消しは無い。
class_name MarkInformationReadUseCase
extends RefCounted

var _read_repository: InformationReadRepository


func _init(read_repository: InformationReadRepository) -> void:
	_read_repository = read_repository


func handle(id: int) -> void:
	_read_repository.mark_read(id)

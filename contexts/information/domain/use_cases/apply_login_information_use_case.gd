## login の応答の information_list をメモリに置く UseCase（login が呼ぶ公開 UseCase。client_design.md 3-4・4-2）。
##
## 目的: login コンテキストは information の型を知らない（X1）ので、辞書のまま受ける
##       （ApplyLoginDataUseCase が sys_player を辞書で受ける前例と同じ）。辞書から InformationItem への変換は
##       InformationItem.parse_list に一本化している。
## 流れ（handle）:
##   1. 辞書の配列を InformationItem にする（読めない行・重複 ID は捨てる）
##   2. メモリの一覧を置き換える（空でも置き換える。古い一覧を残さない）
##   3. 一覧が 1 件以上のときだけ、端末の既読から一覧に無い ID を捨てる（0 件の応答で既読を全部失わないため。5-3）
## login が失敗したときは呼ばれない（LoginUseCase が成功したときだけ呼ぶ）。
class_name ApplyLoginInformationUseCase
extends RefCounted

var _repository: InformationRepository
var _read_repository: InformationReadRepository


func _init(repository: InformationRepository, read_repository: InformationReadRepository) -> void:
	_repository = repository
	_read_repository = read_repository


func handle(raw_items: Array) -> void:
	var items := InformationItem.parse_list(raw_items)
	_repository.replace(items)
	_retain_read(items)


## 置き換えた一覧が 1 件以上のときだけ、既読から一覧に無い ID を捨てる（5-3）。
## 0 件の応答では捨てない（サーバーの一時的な不具合で空が返ったとき、既読を全部失わないため）。
func _retain_read(items: Array[InformationItem]) -> void:
	if items.is_empty():
		return
	var ids: Array[int] = []
	for item in items:
		ids.append(item.id)
	_read_repository.retain_only(ids)

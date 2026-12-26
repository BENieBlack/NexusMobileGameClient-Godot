## 保持の一覧から、そのガチャを外す UseCase（19001〜19003 のとき。gacha client_design.md 4-4・G-U2）。
##
## login で取り直さない（副作用があるため）。次の login の置き換えで正しい一覧に戻る。通信しない。
## 保持に無いガチャを渡しても何も起きない。
class_name RemoveGachaUseCase
extends RefCounted

var _state_repository: GachaStateRepository


func _init(state_repository: GachaStateRepository) -> void:
	_state_repository = state_repository


func handle(mst_gacha_id: String) -> void:
	_state_repository.remove(mst_gacha_id)

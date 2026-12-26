## draw の景品（GachaPrize の配列）を、結果に出す表示値（GachaContentView の配列）にする UseCase（gacha client_design.md 1-8）。
##
## 順序は prize_list のまま（G-F7。並べ替え・合算をしない）。通信しない。
class_name BuildGachaPrizeViewsUseCase
extends RefCounted

var _builder: GachaContentViewBuilder


func _init(builder: GachaContentViewBuilder) -> void:
	_builder = builder


func handle(prizes: Array[GachaPrize]) -> Array[GachaContentView]:
	var views: Array[GachaContentView] = []
	for prize in prizes:
		var view := _builder.build(prize.content_type, prize.content_mst_id, prize.amount)
		view.rarity = prize.rarity
		view.is_guaranteed = prize.is_guaranteed
		views.append(view)
	return views

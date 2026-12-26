## 景品・候補（type・id・数量）を表示用の値（名前・絵の引き方）に直す service（gacha client_design.md 1-7・1-8）。
##
## 規則:
##   item                 名前は mst_item(id) の名前。引けない・空なら名前は空（代替の文字は表示側）。絵は item・id。
##                        mst_item.type が引ければ item_type に入れる（カテゴリの絵のため）
##   unit・equipment・未知 名前の列がマスターに無い（G-U3）ので名前は空。絵は種別のまま渡す（unknown になる）
## マスターを引くのは表示のたび（件数は 10 件ほど）。引けない・Repository が null は名前が空になるだけ。例外にしない。
class_name GachaContentViewBuilder
extends RefCounted

const TYPE_ITEM := "item"

var _mst_item_repository: MstItemRepository


func _init(mst_item_repository: MstItemRepository) -> void:
	_mst_item_repository = mst_item_repository


func build(content_type: String, content_mst_id: String, amount: int) -> GachaContentView:
	var view := GachaContentView.new()
	view.content_type = content_type
	view.content_mst_id = content_mst_id
	view.amount = amount
	view.icon_type = content_type
	view.icon_id = content_mst_id
	if content_type == TYPE_ITEM and _mst_item_repository != null and content_mst_id != "":
		var item := _mst_item_repository.get_by_id(content_mst_id)
		if item != null:
			view.name = item.name
			view.item_type = item.type
	return view

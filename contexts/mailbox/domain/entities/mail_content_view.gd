## 受け取り結果などに出す添付 1 件の表示用の値（client_design.md 5-4）。
##
## 項目:
##   name       表示名（mst_item の名前、引けなければラベル等。MailContentViewBuilder の規則）
##   icon_type  ItemIcon.setup の type（gold などの通貨系は item に読み替え済み）
##   icon_id    ItemIcon.setup の id
##   item_type  mst_item.type（引けたときだけ。カテゴリの絵のため。引けなければ空）
##   amount     付与量
##   type・id   元の種別・ID（合算のキーなどに使う）
class_name MailContentView
extends RefCounted

var name: String = ""
var icon_type: String = ""
var icon_id: String = ""
var item_type: String = ""
var amount: int = 0
var type: String = ""
var id: String = ""


func _init(
	p_name: String = "",
	p_icon_type: String = "",
	p_icon_id: String = "",
	p_item_type: String = "",
	p_amount: int = 0,
	p_type: String = "",
	p_id: String = ""
) -> void:
	name = p_name
	icon_type = p_icon_type
	icon_id = p_icon_id
	item_type = p_item_type
	amount = p_amount
	type = p_type
	id = p_id

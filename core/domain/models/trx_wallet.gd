## trx_wallet の 1 行（通貨の残高。コインなど。client_design.md 2-2。サーバーの api.md の項目名・型）。
##
## 項目: mst_item_id（主キー）・free_amount・paid_amount（数量は整数）・is_delete（削除済みか）。
## 変換（キー無し・null・型違いの扱い）は data 層の応答（UpdatedResourcesResponse）が行い、この型は持つだけ。
class_name TrxWallet
extends RefCounted

var mst_item_id: String = ""
var free_amount: int = 0
var paid_amount: int = 0
var is_delete: bool = false


func _init(
	p_mst_item_id: String = "",
	p_free_amount: int = 0,
	p_paid_amount: int = 0,
	p_is_delete: bool = false
) -> void:
	mst_item_id = p_mst_item_id
	free_amount = p_free_amount
	paid_amount = p_paid_amount
	is_delete = p_is_delete

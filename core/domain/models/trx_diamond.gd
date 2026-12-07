## trx_diamond（有償ダイヤ。X-Platform の platform の 1 行の単数オブジェクト。client_design.md 2-2）。
##
## 項目: platform・paid_amount（整数）・is_delete（削除済みか）。
## free_amount は持たない（サーバーが応答から外した。無償ダイヤは TrxItem の free_diamond。free-diamond-item）。
## 変換は data 層の応答（UpdatedResourcesResponse）が行い、この型は持つだけ。
## S5b まで PlayerState が辞書で持つので、つなぎとして to_dict() で応答と同じ形の辞書に戻せる。
class_name TrxDiamond
extends RefCounted

var platform: String = ""
var paid_amount: int = 0
var is_delete: bool = false


func _init(p_platform: String = "", p_paid_amount: int = 0, p_is_delete: bool = false) -> void:
	platform = p_platform
	paid_amount = p_paid_amount
	is_delete = p_is_delete


## 応答と同じキーの辞書（PlayerState が辞書で持つあいだのつなぎ。S5b で消す）。
func to_dict() -> Dictionary:
	return {"platform": platform, "paid_amount": paid_amount, "is_delete": is_delete}

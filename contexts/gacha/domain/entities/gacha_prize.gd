## draw 応答の prize_list の 1 件（引いた景品。gacha client_design.md 5-1）。
##
## 項目:
##   content_type    item・unit・equipment（未知の値もそのまま持つ。表示側が ID ラベルにする）
##   content_mst_id  景品のマスター ID（数値で来ても文字列）
##   amount          獲得数（契約は 1 以上。欠落・型違いは 0。0 は表示側が「?」にする）
##   rarity          レアリティ（0 以上。欠落は 0）
##   is_guaranteed   確定枠で獲得したか（欠落は偽）
## content_option は使わない（読まない）。判定・計算は持たない。
class_name GachaPrize
extends RefCounted

var content_type: String = ""
var content_mst_id: String = ""
var amount: int = 0
var rarity: int = 0
var is_guaranteed: bool = false


func _init(
	p_content_type: String = "",
	p_content_mst_id: String = "",
	p_amount: int = 0,
	p_rarity: int = 0,
	p_is_guaranteed: bool = false
) -> void:
	content_type = p_content_type
	content_mst_id = p_content_mst_id
	amount = p_amount
	rarity = p_rarity
	is_guaranteed = p_is_guaranteed

## 一覧の添付 1 件（POST /mailbox/list の content_list の 1 要素。client_design.md 4-3）。
##
## 受け取り結果（received_content_list・delivery_content_list の type・id・amount）も同じ形で表せるので、
## content_type に type、content_mst_id に id を入れて共用する（結果の行は label・rarity が空）。
## 項目:
##   content_type        種別（item・gold・stamina・custom など。未知の種別でも落とさない）
##   content_mst_id      ID（文字列。null → 空）
##   content_type_label  種別のラベル（サーバーが返す。null → 空）
##   amount              付与量（一覧・結果とも付与量。数量 0 の添付は一覧の Response が除くのでここには入らない）
##   rarity              C / UC / R / SR / SSR / UR。null → 空（空は出さない）
##   is_highlight        強調表示か
class_name MailContent
extends RefCounted

## 受け取れない種別（5-7）。サーバーは付与できず INTERNAL_ERROR にする
const TYPE_CUSTOM := "custom"

var content_type: String = ""
var content_mst_id: String = ""
var content_type_label: String = ""
var amount: int = 0
var rarity: String = ""
var is_highlight: bool = false


func _init(
	p_content_type: String = "",
	p_content_mst_id: String = "",
	p_amount: int = 0,
	p_content_type_label: String = "",
	p_rarity: String = "",
	p_is_highlight: bool = false
) -> void:
	content_type = p_content_type
	content_mst_id = p_content_mst_id
	amount = p_amount
	content_type_label = p_content_type_label
	rarity = p_rarity
	is_highlight = p_is_highlight

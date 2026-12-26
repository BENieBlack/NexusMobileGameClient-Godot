## 詳細の引くボタン 1 つ分の表示値（回数・消費・引けない理由）。gacha client_design.md 1-5。
##
## 項目:
##   draw_count       1 か 10 など
##   cost_type        diamond・paid_diamond・item
##   cost_mst_id      item のときのアイテム ID（それ以外は空）
##   cost_item_name   item の名前（mst_item_id から引けたときだけ。引けなければ空。代替の文字は表示側）
##   cost_amount      消費量
##   owned_amount     今の所持量（表示専用。GetOwnedAmountUseCase）
##   block_reason     引けない理由（NONE なら引ける。サーバーの判定の代わりではない）
class_name GachaDrawOption
extends RefCounted

var draw_count: int = 0
var cost_type: String = ""
var cost_mst_id: String = ""
var cost_item_name: String = ""
var cost_amount: int = 0
var owned_amount: int = 0
var block_reason: GachaBlockReason.Reason = GachaBlockReason.Reason.NONE


## 表示の上で引けるか（理由が NONE）。
func can_draw() -> bool:
	return block_reason == GachaBlockReason.Reason.NONE

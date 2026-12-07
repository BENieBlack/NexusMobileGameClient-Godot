## ダイヤの合計を求める純粋関数（client_design.md 4-2。F9 の例外）。
##
## 規則（これだけ）:
##   有償 = diamond.paid_amount（null・削除行 → 0）
##   無償 = items の mst_item_id == "free_diamond" の行の free_amount の合計（削除行は除く。行なし → 0）
##   合計 = 有償 + 無償
## 無償は trx_item の 1 行に集約された（free-diamond-item）。TrxDiamond は free_amount を持たない
## （旧サーバー・誤配信でキーが来ても、変換の段階で読まないので二重に数えない）。
## trx_item の paid_amount は足さない（有償は diamond だけ）。
## platform はここでは見ない（応答がすでに端末の platform の行だけ）。
class_name DiamondTotal
extends RefCounted


static func calculate(diamond: TrxDiamond, items: Array[TrxItem]) -> int:
	var total := 0
	# diamond が null（行なし）なら足さない。削除行は無いものとして扱う
	if diamond != null and not diamond.is_delete:
		total += diamond.paid_amount
	for row in items:
		if row.mst_item_id != PlayerResourceIds.FREE_DIAMOND:
			continue
		if row.is_delete:
			continue
		# 有償（paid_amount）は足さない
		total += row.free_amount
	return total

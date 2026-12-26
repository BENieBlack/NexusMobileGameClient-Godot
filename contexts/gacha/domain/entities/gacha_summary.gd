## 一覧の 1 行の表示値（MstGacha + TrxGacha + 日次の残り）。gacha client_design.md 3-2。
##
## 項目:
##   mst_gacha_id・title（l10n。行が無いときは空。代替の文字は表示側）
##   has_step_up・current_step  ステップ式の印と、現在のステップ
##   daily_limit                0 = 無制限
##   daily_draw_count           保持している本日の引いた回数（login・draw で置き換わる）
## 日次の「本日 N / M 回」は daily_limit > 0 のときだけ出す（has_daily_limit）。
class_name GachaSummary
extends RefCounted

var mst_gacha_id: String = ""
var title: String = ""
var has_step_up: bool = false
var current_step: int = 1
var daily_limit: int = 0
var daily_draw_count: int = 0


## 日次の上限があるか（「本日 N / M 回」を出すか）。
func has_daily_limit() -> bool:
	return daily_limit > 0


## 日次の残り回数。上限が無いときは -1（無制限）。0 未満にはしない。
func daily_remaining() -> int:
	if daily_limit <= 0:
		return -1
	return maxi(daily_limit - daily_draw_count, 0)

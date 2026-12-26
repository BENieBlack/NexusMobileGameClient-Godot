## 確定枠の候補の選択（gacha client_design.md 1-7）の判断結果。
##
## 項目:
##   needs_selection  引く前に候補を選ばせるか（現在のステップに、有効で selection_type = choice の行がある）
##   candidates       並べる候補（sort_order 昇順。有効な行だけ）。needs_selection が真で空なら、
##                    マスターが読めない・全件無効（画面は「候補を表示できません」を出して引かない）
class_name GachaCandidates
extends RefCounted

var needs_selection: bool = false
var candidates: Array[GachaContentView] = []

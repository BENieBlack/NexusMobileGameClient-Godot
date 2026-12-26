## draw 応答の next_step_info（次のステップ。gacha client_design.md 5-1）。
##
## 項目: step_number（次のステップ番号）・draw_count（そのステップの回数）。
## 結果に「次はステップ N（M 回）」を出す材料。has_next_step が偽のときは作らない（DrawGachaResult.next_step が null）。
class_name GachaNextStep
extends RefCounted

var step_number: int = 0
var draw_count: int = 0


func _init(p_step_number: int = 0, p_draw_count: int = 0) -> void:
	step_number = p_step_number
	draw_count = p_draw_count

## trx_stamina の 1 行（スタミナ。type ごとに 1 行。client_design.md 2-2）。
##
## 項目:
##   type                     主キー（normal など）
##   current_stamina          現在値（整数）
##   recovery_rate_multiplier 回復倍率。サーバーは "1.00" のような文字列。数値で来ても文字列にして持つ
##                            （読めない値は空文字。読む側は 100 倍の整数にして、読めなければ 0 として扱う）
##   last_recovery_at         最後の回復の時刻（Y-m-d H:i:s の文字列。読めなければ空文字）
##   is_delete                削除済みか
## 変換は data 層の応答（UpdatedResourcesResponse）が行い、この型は持つだけ。
## S5b まで PlayerState が辞書で持つので、つなぎとして to_dict() で応答と同じ形の辞書に戻せる。
class_name TrxStamina
extends RefCounted

var type: String = ""
var current_stamina: int = 0
var recovery_rate_multiplier: String = ""
var last_recovery_at: String = ""
var is_delete: bool = false


func _init(
	p_type: String = "",
	p_current_stamina: int = 0,
	p_recovery_rate_multiplier: String = "",
	p_last_recovery_at: String = "",
	p_is_delete: bool = false
) -> void:
	type = p_type
	current_stamina = p_current_stamina
	recovery_rate_multiplier = p_recovery_rate_multiplier
	last_recovery_at = p_last_recovery_at
	is_delete = p_is_delete


## 応答と同じキーの辞書（PlayerState が辞書で持つあいだのつなぎ。S5b で消す）。
func to_dict() -> Dictionary:
	return {
		"type": type,
		"current_stamina": current_stamina,
		"recovery_rate_multiplier": recovery_rate_multiplier,
		"last_recovery_at": last_recovery_at,
		"is_delete": is_delete,
	}

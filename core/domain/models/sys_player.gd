## sys_player（プレイヤー本人の 1 行。client_design.md 2-2。S5b。サーバーの api.md の項目名・型）。
##
## 項目: my_id・name・level・level_exp・vip_point・total_paid_amount・last_login_at。
## 変換（キー無し・null・型違いの扱い）は data 層の応答（LoginResponse）が行い、この型は持つだけ。
##   level は読めなければ -1（レベル不明。ホームは最大スタミナを計算しない側に倒す）。
##   total_paid_amount はサーバーが "0.00" のような文字列で返すことがあるが、表示に使っていないので
##   整数（読めなければ 0）で持つ。
class_name SysPlayer
extends RefCounted

var my_id: String = ""
var name: String = ""
var level: int = -1
var level_exp: int = 0
var vip_point: int = 0
var total_paid_amount: int = 0
var last_login_at: String = ""


func _init(
	p_my_id: String = "",
	p_name: String = "",
	p_level: int = -1,
	p_level_exp: int = 0,
	p_vip_point: int = 0,
	p_total_paid_amount: int = 0,
	p_last_login_at: String = ""
) -> void:
	my_id = p_my_id
	name = p_name
	level = p_level
	level_exp = p_level_exp
	vip_point = p_vip_point
	total_paid_amount = p_total_paid_amount
	last_login_at = p_last_login_at

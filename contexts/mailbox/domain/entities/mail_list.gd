## 一覧の応答（mailbox_list・unread_counts・total_unread。client_design.md 4-3）。
##
## unread_counts はカテゴリ名 → 未読数。未読が 0 のカテゴリはキーが無いので、unread_count_of で 0 を既定にして引く。
## 未読数は絞り込みの影響を受けない（サーバー仕様）。
class_name MailList
extends RefCounted

var mails: Array[MailItem] = []
var unread_counts: Dictionary = {}
var total_unread: int = 0


func _init(
	p_mails: Array[MailItem] = [], p_unread_counts: Dictionary = {}, p_total_unread: int = 0
) -> void:
	mails = p_mails
	unread_counts = p_unread_counts
	total_unread = p_total_unread


## カテゴリの未読数（キーが無ければ 0）。
func unread_count_of(category: String) -> int:
	return int(unread_counts.get(category, 0))

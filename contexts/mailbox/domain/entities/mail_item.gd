## 一覧の 1 通（POST /mailbox/list の mailbox_list の 1 要素。client_design.md 4-3）。
##
## 状態の判定は is_unread（Q9。is_opened は読まない）。添付の有無は contents（数量 0 を除いたもの）が
## 空かで決める（has_content は使わない。除く処理は MailboxListResponse が行う）。
## 表示の可否の規則（is_receivable）だけを持つ。判断の最終はサーバー。
class_name MailItem
extends RefCounted

var trx_mailbox_id: int = 0
var mst_mailbox_id: String = ""
var title: String = ""
var body: String = ""
var category: String = ""
var category_label: String = ""
var priority: String = ""
var priority_label: String = ""
## "#RRGGBB"。読めない・空のときの灰は表示側が決める
var priority_color: String = ""
var sender_type_label: String = ""
var sender_name: String = ""
var is_unread: bool = false
var is_received: bool = false
var is_protected: bool = false
var is_expired: bool = false
var expires_at: String = ""
var read_at: String = ""
var received_at: String = ""
var created_at: String = ""
## 数量 0 を除いた添付
var contents: Array[MailContent] = []


## 添付があるか（0 数量だけのメールは false。「添付なし」として扱う）。
func has_contents() -> bool:
	return not contents.is_empty()


## 受け取れない種別（custom）の添付を含むか（単体の受け取りを無効にする判定。5-7・MB-U1）。
func has_unreceivable_content() -> bool:
	for content in contents:
		if content.content_type == MailContent.TYPE_CUSTOM:
			return true
	return false


## 単体の「受け取る」を出して有効にしてよいか（3-2・1-3）。
## 添付あり・未受け取り・期限切れでない・custom を含まない。
func is_receivable() -> bool:
	return has_contents() and not is_received and not is_expired and not has_unreceivable_content()

## 一覧の絞り込みの条件（client_design.md 1-6・4-1）。
##
## 目的: 画面の 4 つの条件（カテゴリ・優先度・未読のみ・ロック中のみ）を持ち、POST /mailbox/list に送る本文を作る。
## 送るのは有効な条件だけ（無効なものはキーごと送らない）。条件なしは {}。
## 値の集合はサーバーの Category・Priority の値と同じ文字（二重管理。MB-P6）。
class_name MailFilter
extends RefCounted

const CATEGORIES: Array[String] = [
	"system", "battle", "alliance", "friend", "trade", "reward", "personal"
]
const PRIORITIES: Array[String] = ["urgent", "important", "normal"]

## 空はすべて
var category: String = ""
var priority: String = ""
var only_unread: bool = false
var only_locked: bool = false


func _init(
	p_category: String = "",
	p_priority: String = "",
	p_only_unread: bool = false,
	p_only_locked: bool = false
) -> void:
	category = p_category
	priority = p_priority
	only_unread = p_only_unread
	only_locked = p_only_locked


## 4 つのどれかが有効か（空の一覧で「条件に合うメールがありません」を出すかの判定）。
func is_active() -> bool:
	return category != "" or has_non_category_condition()


## 一括受け取りに反映されない条件（優先度・未読のみ・ロック中のみ）のどれかが有効か（確認の注意文。1-3）。
func has_non_category_condition() -> bool:
	return priority != "" or only_unread or only_locked


## POST /mailbox/list の本文。有効な条件だけを入れる。
func to_body() -> Dictionary:
	var body := {}
	if category != "":
		body["category"] = category
	if priority != "":
		body["priority"] = priority
	if only_unread:
		body["only_unread"] = true
	if only_locked:
		body["only_locked"] = true
	return body

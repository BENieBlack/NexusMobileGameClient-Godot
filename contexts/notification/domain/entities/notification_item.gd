## 通知 1 件（POST /notification/list の notification_list の 1 要素。client_design.md 4-4）。
##
## 目的: 辞書から値を読む規則を from_dict に一本化する。読み取りだけで、Node・FileAccess に依存しない（D2）。
## 読む項目（項目名の正はサーバーの api.md）: trx_notification_id・type・title・body・is_read・created_at。
##   payload・read_at は読まない（一覧は使わない。決定 C3 / NC-P10）。
## null・欠落・型違い: ID が数値でないときだけ行ごと捨てる（from_dict が null）。ほかの文字列は空文字、
##   is_read は読めなければ偽（未読。押せば read で整うので安全側）。type の未知の値はそのまま持つ。
class_name NotificationItem
extends RefCounted

## trx_notification_id。read にそのまま渡す
var id: int = 0
var type: String = ""
var title: String = ""
var body: String = ""
var is_read: bool = false
## 作成日時（Y-m-d H:i:s・UTC）。空なら日時を出さない
var created_at: String = ""


func _init(
	p_id: int = 0,
	p_type: String = "",
	p_title: String = "",
	p_body: String = "",
	p_is_read: bool = false,
	p_created_at: String = ""
) -> void:
	id = p_id
	type = p_type
	title = p_title
	body = p_body
	is_read = p_is_read
	created_at = p_created_at


## 1 件の辞書から作る。ID が無い・数値でないときは null（呼び出し側がその行を捨てる）。
## Godot は JSON の数値を float で持つので、ID は int に直す。
static func from_dict(data: Dictionary) -> NotificationItem:
	var raw_id: Variant = data.get("trx_notification_id", null)
	if not (raw_id is int or raw_id is float):
		return null
	return NotificationItem.new(
		int(raw_id),
		_string_of(data.get("type", null)),
		_string_of(data.get("title", null)),
		_string_of(data.get("body", null)),
		_bool_of(data.get("is_read", null)),
		_string_of(data.get("created_at", null))
	)


## 配列（応答の notification_list）から作る。辞書でない要素・ID が数値でない行は捨て、同じ ID が重複したら
## 最初の 1 件だけを残す（既読の更新と行の対応を壊さないため）。順序は入力のまま。捨てた件数は警告に出す。
static func parse_list(rows: Array) -> Array[NotificationItem]:
	var items: Array[NotificationItem] = []
	var seen := {}
	var dropped := 0
	for row in rows:
		var item: NotificationItem = null
		if row is Dictionary:
			item = from_dict(row)
		if item == null or seen.has(item.id):
			dropped += 1
			continue
		seen[item.id] = true
		items.append(item)
	if dropped > 0:
		push_warning("通知の一覧で読めない行・重複を %d 件捨てました" % dropped)
	return items


## 文字列だけを受け取る。null・欠落・文字列でない値は空文字。
static func _string_of(value: Variant) -> String:
	return value if value is String else ""


## 真偽値。bool はそのまま、数値は 0 以外が真（0/1 の整数を読む）。それ以外（null・文字列）は偽（未読）。
static func _bool_of(value: Variant) -> bool:
	if value is bool:
		return value
	if value is int or value is float:
		return value != 0
	return false

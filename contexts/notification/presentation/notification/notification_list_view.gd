## 通知画面の行の一覧（行の生成・既読の見た目・表示中の件数の問い合わせ）。
##
## 目的: notification_presenter.gd から、表示中の通知と行（trx_notification_id → NotificationRow）の持ち方を切り出した。
##       何を取るか・いつ既読にするかは決めない。渡された一覧を行にし、行の押下をシグナルで伝えるだけ（client_design.md 1-4）。
class_name NotificationListView
extends RefCounted

signal row_pressed(trx_notification_id: int)

const ROW_SCENE := preload(
	"res://contexts/notification/presentation/notification/notification_row.tscn"
)

var _row_list: VBoxContainer
var _items: Array[NotificationItem] = []
## 行（trx_notification_id → NotificationRow）
var _rows: Dictionary = {}


func _init(row_list: VBoxContainer) -> void:
	_row_list = row_list


## 行を作り直す（一覧の取得に成功したときだけ）。
func set_items(items: Array[NotificationItem]) -> void:
	_items = items
	_rows.clear()
	for child in _row_list.get_children():
		_row_list.remove_child(child)
		child.queue_free()
	for item in _items:
		var row: NotificationRow = ROW_SCENE.instantiate()
		_row_list.add_child(row)
		row.setup(item)
		row.pressed.connect(func(id: int) -> void: row_pressed.emit(id))
		_rows[item.id] = row


func is_empty() -> bool:
	return _items.is_empty()


## 「すべて既読」を押せるかの判定用（presenter の _can_read_all）。
## 未読の行を持っているか（表示中の行の既読の見た目ではなく、保持している通知の is_read）。
func has_unread_item() -> bool:
	for item in _items:
		if not item.is_read:
			return true
	return false


## 指定の行が表示中で、まだ既読でないか。
func is_unread_row(trx_notification_id: int) -> bool:
	var row: NotificationRow = _rows.get(trx_notification_id, null)
	return row != null and not row.is_read


## 1 行を既読の見た目にする。
func mark_read(trx_notification_id: int) -> void:
	var row: NotificationRow = _rows.get(trx_notification_id, null)
	if row != null and is_instance_valid(row):
		row.mark_read()


## 表示中の全行を既読の見た目にする（応答の unread_count が 0 でなくても全行）。
func mark_all_read() -> void:
	for row: NotificationRow in _rows.values():
		if is_instance_valid(row):
			row.mark_read()


## 行の指定（"#<n>"＝表示順の 1 始まりか、タイトル全文）の行。無ければ null。
func row_of(spec: String) -> NotificationRow:
	if spec.begins_with("#") and spec.substr(1).is_valid_int():
		var index := spec.substr(1).to_int() - 1
		if index >= 0 and index < _items.size():
			return _rows.get(_items[index].id, null)
		return null
	for item in _items:
		if item.title == spec:
			return _rows.get(item.id, null)
	return null


## 表示順のタイトル。
func displayed_titles() -> Array[String]:
	var titles: Array[String] = []
	for item in _items:
		titles.append(item.title)
	return titles


## 表示している行のうち未読の件数。
func displayed_unread_count() -> int:
	var count := 0
	for item in _items:
		if not item.is_read:
			count += 1
	return count

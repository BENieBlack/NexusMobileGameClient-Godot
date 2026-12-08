## お知らせ画面の一覧とタブ（行の生成・タブの構築と「●」・絞り込み・既読の見た目・表示中の件数の問い合わせ）。
##
## 目的: information_presenter.gd から、表示中のお知らせ・選んだカテゴリ・行とタブのボタンの持ち方を切り出した。
##       何を取るか・いつ既読にするかは決めない。渡された一覧を category で絞って行にし、行・タブの押下を
##       シグナルで伝えるだけ（client_design.md 1-4）。
class_name InformationListView
extends RefCounted

signal row_pressed(information_id: int)
signal tab_pressed(code: String)

const TAB_MIN_WIDTH := 190
const ROW_SCENE := preload(
	"res://contexts/information/presentation/information/information_row.tscn"
)

var _row_list: VBoxContainer
var _tabs_box: HBoxContainer
var _entries: Array[InformationEntry] = []
var _category: String = InformationText.DEFAULT_TAB
## 行（information_id → InformationRow）とタブ（コード → Button）
var _rows: Dictionary = {}
var _tab_buttons: Dictionary = {}


func _init(row_list: VBoxContainer, tabs_box: HBoxContainer) -> void:
	_row_list = row_list
	_tabs_box = tabs_box


## タブのボタンを作る（1 回だけ。先頭の「重要」から）。
func build_tabs() -> void:
	var group := ButtonGroup.new()
	for code in InformationText.TAB_CODES:
		var button := Button.new()
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = code == _category
		button.custom_minimum_size = Vector2(TAB_MIN_WIDTH, 68)
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		button.add_theme_font_size_override("font_size", 28)
		button.text = InformationText.tab_label(code)
		InformationText.style_toggle(button)
		button.pressed.connect(func() -> void: tab_pressed.emit(code))
		_tabs_box.add_child(button)
		_tab_buttons[code] = button


## 持っている一覧を差し替える（行はまだ作り直さない。render_rows で作る）。
func set_entries(entries: Array[InformationEntry]) -> void:
	_entries = entries


## 選ぶカテゴリ（タブのコード）を変える（行はまだ作り直さない）。
func set_category(code: String) -> void:
	_category = code


func category() -> String:
	return _category


## 一覧全体（カテゴリで絞る前）が 0 件か。
func has_no_entries() -> bool:
	return _entries.is_empty()


## 今のタブの行を作り直し、タブの「●」を更新して、表示した件数を返す。
func render_rows() -> int:
	_rows.clear()
	for child in _row_list.get_children():
		_row_list.remove_child(child)
		child.queue_free()
	var shown := _filtered_entries()
	for entry in shown:
		var row: InformationRow = ROW_SCENE.instantiate()
		_row_list.add_child(row)
		row.setup(entry)
		row.pressed_information.connect(func(id: int) -> void: row_pressed.emit(id))
		_rows[entry.item.id] = row
	update_tabs()
	return shown.size()


## タブの文字を更新する（未読のあるタブに「●」）。
func update_tabs() -> void:
	for code in _tab_buttons:
		var button: Button = _tab_buttons[code]
		button.text = InformationText.tab_text(
			InformationText.tab_label(code), _has_unread_in(code)
		)


## 1 件を既読にして、行・タブの「●」を即時に更新する。一覧に無ければ false。
func mark_read(information_id: int) -> bool:
	var entry := find_entry(information_id)
	if entry == null:
		return false
	entry.is_unread = false
	var row: InformationRow = _rows.get(information_id, null)
	if row != null and is_instance_valid(row):
		row.setup(entry)
	update_tabs()
	return true


func find_entry(information_id: int) -> InformationEntry:
	for entry in _entries:
		if entry.item.id == information_id:
			return entry
	return null


## 表示順のタイトル（タブで絞った後の行）。
func displayed_titles() -> Array[String]:
	var titles: Array[String] = []
	for entry in _filtered_entries():
		titles.append(entry.item.title)
	return titles


## 表示している行のうち未読の件数。
func displayed_unread_count() -> int:
	var count := 0
	for entry in _filtered_entries():
		if entry.is_unread:
			count += 1
	return count


## 行の指定（"#<n>"＝表示順の 1 始まりか、タイトル全文）の行。無ければ null。
func row_of(spec: String) -> InformationRow:
	var shown := _filtered_entries()
	if spec.begins_with("#") and spec.substr(1).is_valid_int():
		var index := spec.substr(1).to_int() - 1
		if index >= 0 and index < shown.size():
			return _rows.get(shown[index].item.id, null)
		return null
	for entry in shown:
		if entry.item.title == spec:
			return _rows.get(entry.item.id, null)
	return null


## code のタブ（そのカテゴリ）に未読があるか。未知のカテゴリのお知らせはどのタブにも効かない。
func _has_unread_in(code: String) -> bool:
	for entry in _entries:
		if entry.is_unread and entry.item.category == code:
			return true
	return false


## 今のタブ（選んだカテゴリ）で見せる一覧（サーバーの順のまま絞るだけ。未知のカテゴリは出ない）。
func _filtered_entries() -> Array[InformationEntry]:
	var shown: Array[InformationEntry] = []
	for entry in _entries:
		if entry.item.category == _category:
			shown.append(entry)
	return shown

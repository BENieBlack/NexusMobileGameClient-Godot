## メール画面の絞り込みの部品（カテゴリのタブ・優先度・未読のみ・ロック中のみ）。
##
## 目的: mailbox_presenter.gd から、絞り込みの条件（MailFilter）と、それを操作する部品の組み立て・同期・
##       通信中の無効化を切り出した。条件を変えたら changed を出すだけで、list の取り直しは presenter が行う。
##       通信中・離脱中は is_blocked で受けず、部品の見た目を条件に戻す（同時 1 リクエスト。client_design.md 1-4）。
class_name MailboxFilterBar
extends RefCounted

## 利用者の操作で条件が変わった（list の取り直しが要る）
signal changed

const TAB_MIN_WIDTH := 190

## 今の絞り込みの条件（解除すると別の MailFilter に替わるので、持ち続けず都度ここから読む）
var filter: MailFilter = MailFilter.new()

var _is_blocked: Callable
var _priority_button: OptionButton
var _unread_only_button: Button
var _locked_only_button: Button
var _tab_buttons: Dictionary = {}


## root は画面のルート（Mailbox）。is_blocked は「操作を受けない状態か」を返す Callable。
func setup(root: Node, is_blocked: Callable) -> void:
	_is_blocked = is_blocked
	_priority_button = root.get_node("Margin/Root/FilterRow/PriorityButton")
	_unread_only_button = root.get_node("Margin/Root/FilterRow/UnreadOnlyButton")
	_locked_only_button = root.get_node("Margin/Root/FilterRow/LockedOnlyButton")
	_build_tabs(root.get_node("Margin/Root/CategoryScroll/CategoryTabs"))
	_build_priority_options()
	MailboxText.style_toggle(_unread_only_button)
	MailboxText.style_toggle(_locked_only_button)
	_priority_button.item_selected.connect(_on_priority_selected)
	_unread_only_button.toggled.connect(_on_unread_only_toggled)
	_locked_only_button.toggled.connect(_on_locked_only_toggled)
	sync()


## 条件を初期化して（絞り込みの解除）、部品の見た目を合わせる。changed は出さない。
func reset() -> void:
	filter = MailFilter.new()
	sync()


## 絞り込みの部品の見た目を filter に合わせる（解除のとき。シグナルは出さない）。
func sync() -> void:
	for category in _tab_buttons:
		(_tab_buttons[category] as Button).set_pressed_no_signal(category == filter.category)
	var priority_index := 0
	for i in range(_priority_button.item_count):
		if _priority_button.get_item_metadata(i) == filter.priority:
			priority_index = i
	_priority_button.select(priority_index)
	_unread_only_button.set_pressed_no_signal(filter.only_unread)
	_locked_only_button.set_pressed_no_signal(filter.only_locked)


## 通信中の切り替え。タブ・絞り込みを無効にする。
func set_disabled(disabled: bool) -> void:
	for category in _tab_buttons:
		(_tab_buttons[category] as Button).disabled = disabled
	_priority_button.disabled = disabled
	_unread_only_button.disabled = disabled
	_locked_only_button.disabled = disabled


## タブの文字「<ラベル>（<未読数>）」を更新する。未読数は絞り込みの影響を受けない（サーバー仕様）。
func update_tabs(mail_list: MailList) -> void:
	for category in _tab_buttons:
		var button: Button = _tab_buttons[category]
		if category == "":
			button.text = MailboxText.tab_text(MailboxText.tab_all(), mail_list.total_unread)
		else:
			button.text = MailboxText.tab_text(
				MailboxText.category_label(category), mail_list.unread_count_of(category)
			)


func _build_tabs(tabs_box: HBoxContainer) -> void:
	var group := ButtonGroup.new()
	var categories: Array[String] = [""]
	categories.append_array(MailFilter.CATEGORIES)
	for category in categories:
		var button := Button.new()
		button.toggle_mode = true
		button.button_group = group
		button.custom_minimum_size = Vector2(TAB_MIN_WIDTH, 68)
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		button.add_theme_font_size_override("font_size", 28)
		button.text = (
			MailboxText.tab_all() if category == "" else MailboxText.category_label(category)
		)
		MailboxText.style_toggle(button)
		button.pressed.connect(_on_tab_pressed.bind(category))
		tabs_box.add_child(button)
		_tab_buttons[category] = button


func _build_priority_options() -> void:
	_priority_button.clear()
	var priorities: Array[String] = [""]
	priorities.append_array(MailFilter.PRIORITIES)
	for priority in priorities:
		_priority_button.add_item(MailboxText.priority_option_text(priority))
		_priority_button.set_item_metadata(_priority_button.item_count - 1, priority)


func _on_tab_pressed(category: String) -> void:
	if _is_blocked.call() or category == filter.category:
		sync()
		return
	filter.category = category
	changed.emit()


func _on_priority_selected(index: int) -> void:
	if _is_blocked.call():
		sync()
		return
	filter.priority = str(_priority_button.get_item_metadata(index))
	changed.emit()


func _on_unread_only_toggled(pressed: bool) -> void:
	if _is_blocked.call():
		sync()
		return
	filter.only_unread = pressed
	changed.emit()


func _on_locked_only_toggled(pressed: bool) -> void:
	if _is_blocked.call():
		sync()
		return
	filter.only_locked = pressed
	changed.emit()

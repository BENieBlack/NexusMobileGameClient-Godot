## NotificationRow（一覧の 1 行。client_design.md 1-3・8-1）の単体テスト。
extends GdUnitTestSuite

const ROW_SCENE := "res://contexts/notification/presentation/notification/notification_row.tscn"

var _saved_locale: String = ""


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	TranslationServer.set_locale(LocaleCode.DEFAULT)


func after_test() -> void:
	TranslationServer.set_locale(_saved_locale)


func _item(is_read: bool, title: String = "フレンド申請", body: String = "本文です") -> NotificationItem:
	return NotificationItem.new(
		7, "friend_apply_received", title, body, is_read, "2026-12-05 21:30:00"
	)


func _row(item: NotificationItem) -> NotificationRow:
	var row: NotificationRow = load(ROW_SCENE).instantiate()
	add_child(auto_free(row))
	row.setup(item)
	return row


func _label(node: Node, path: String) -> Label:
	return node.get_node(path) as Label


## 前提: 未読。期待: 「●」あり・本文・「分類｜日時」・帯は分類の色・不透明度 0.95。
func test_unread_look() -> void:
	var row := _row(_item(false))
	assert_bool(row.is_read).is_false()
	assert_bool(_label(row, "Margin/HBox/VBox/TitleRow/UnreadDot").visible).is_true()
	assert_str(_label(row, "Margin/HBox/VBox/TitleRow/TitleLabel").text).is_equal("フレンド申請")
	assert_str(_label(row, "Margin/HBox/VBox/BodyLabel").text).is_equal("本文です")
	assert_str(_label(row, "Margin/HBox/VBox/MetaLabel").text).is_equal("フレンド｜12/05 21:30")
	assert_object((row.get_node("Margin/HBox/Stripe") as ColorRect).color).is_equal(
		Color("#3E8EF7")
	)
	var style := row.get_theme_stylebox("panel") as StyleBoxFlat
	assert_float(style.bg_color.a).is_equal_approx(0.95, 0.001)


## 前提: 既読。期待: 「●」なし・不透明度 0.8。
func test_read_look() -> void:
	var row := _row(_item(true))
	assert_bool(row.is_read).is_true()
	assert_bool(_label(row, "Margin/HBox/VBox/TitleRow/UnreadDot").visible).is_false()
	var style := row.get_theme_stylebox("panel") as StyleBoxFlat
	assert_float(style.bg_color.a).is_equal_approx(0.8, 0.001)


## 前提: 未読の行。操作: mark_read()。期待: 既読の見た目に変わり、item.is_read も真になる。
func test_mark_read_switches_look() -> void:
	var row := _row(_item(false))
	row.mark_read()
	assert_bool(row.is_read).is_true()
	assert_bool(row.item.is_read).is_true()
	assert_bool(_label(row, "Margin/HBox/VBox/TitleRow/UnreadDot").visible).is_false()


## 前提: タイトルが空・本文が空。期待: 「（タイトルなし）」・本文の行は省く。
func test_empty_title_and_body() -> void:
	var row := _row(_item(false, "", ""))
	assert_str(_label(row, "Margin/HBox/VBox/TitleRow/TitleLabel").text).is_equal("（タイトルなし）")
	assert_bool(_label(row, "Margin/HBox/VBox/BodyLabel").visible).is_false()


## 前提: 長い本文。期待: 折り返して全部出し（行数の上限なし）、行の高さが最小の高さより大きくなる。
func test_long_body_wraps_and_grows() -> void:
	var body := "とても長い本文です。".repeat(60)
	var row := _row(_item(false, "t", body))
	row.size = Vector2(984, 0)
	await get_tree().process_frame
	await get_tree().process_frame
	var label := _label(row, "Margin/HBox/VBox/BodyLabel")
	assert_str(label.text).is_equal(body)
	assert_int(label.max_lines_visible).is_equal(-1)
	assert_float(row.get_combined_minimum_size().y).is_greater(144.0)


## 前提: 行をタップ（press）。期待: pressed が trx_notification_id つきで 1 回出る。
func test_press_emits_id() -> void:
	var row := _row(_item(false))
	var ids: Array[int] = []
	row.pressed.connect(func(id: int) -> void: ids.append(id))
	row.press()
	assert_array(ids).is_equal([7])

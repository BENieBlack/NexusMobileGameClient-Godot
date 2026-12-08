## NotificationListView（行の一覧。client_design.md 1-4）の単体テスト。
extends GdUnitTestSuite


func _item(id: int, is_read: bool, title: String) -> NotificationItem:
	return NotificationItem.new(
		id, "friend_apply_received", title, "本文", is_read, "2026-12-05 21:30:00"
	)


func _view() -> NotificationListView:
	var box := VBoxContainer.new()
	add_child(auto_free(box))
	var view := NotificationListView.new(box)
	var items: Array[NotificationItem] = [_item(2, false, "A"), _item(1, true, "B")]
	view.set_items(items)
	return view


## 期待: 表示順のタイトル・未読件数・"#n" とタイトルでの行の指定が効く。
func test_queries() -> void:
	var view := _view()
	assert_array(view.displayed_titles()).is_equal(["A", "B"])
	assert_int(view.displayed_unread_count()).is_equal(1)
	assert_bool(view.is_empty()).is_false()
	assert_bool(view.has_unread_item()).is_true()
	assert_object(view.row_of("#1")).is_not_null()
	assert_object(view.row_of("B")).is_not_null()
	assert_object(view.row_of("#3")).is_null()
	assert_object(view.row_of("無い")).is_null()


## 期待: mark_read で 1 行、mark_all_read で全行が既読の見た目になる。
func test_mark_read() -> void:
	var view := _view()
	assert_bool(view.is_unread_row(2)).is_true()
	assert_bool(view.is_unread_row(1)).is_false()
	view.mark_read(2)
	assert_bool(view.is_unread_row(2)).is_false()
	view.mark_all_read()
	assert_bool(view.row_of("#2").is_read).is_true()


## 期待: set_items を呼び直すと古い行は消え、新しい一覧だけになる。
func test_set_items_replaces_rows() -> void:
	var view := _view()
	var items: Array[NotificationItem] = [_item(9, false, "C")]
	view.set_items(items)
	assert_array(view.displayed_titles()).is_equal(["C"])
	assert_object(view.row_of("A")).is_null()
	assert_object(view.row_of("#1")).is_not_null()


## 期待: 行を押すと row_pressed が id つきで出る。
func test_row_pressed_is_forwarded() -> void:
	var view := _view()
	var pressed: Array[int] = []
	view.row_pressed.connect(func(id: int) -> void: pressed.append(id))
	view.row_of("#1").press()
	assert_array(pressed).is_equal([2])

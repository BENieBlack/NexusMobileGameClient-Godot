## InformationListView（一覧とタブ。client_design.md 1-4）の単体テスト。
extends GdUnitTestSuite


func _entry(id: int, category: String, is_unread: bool, title: String) -> InformationEntry:
	var item := SysInformation.new()
	item.id = id
	item.category = category
	item.title = title
	return InformationEntry.new(item, is_unread)


func _view() -> InformationListView:
	var box := VBoxContainer.new()
	var tabs := HBoxContainer.new()
	add_child(auto_free(box))
	add_child(auto_free(tabs))
	var view := InformationListView.new(box, tabs)
	view.build_tabs()
	var entries: Array[InformationEntry] = [
		_entry(3, "important", true, "A"),
		_entry(2, "event", true, "B"),
		_entry(1, "important", false, "C"),
		_entry(9, "unknown", true, "X"),
	]
	view.set_entries(entries)
	return view


## 期待: 既定は「重要」。カテゴリで絞り、サーバーの順を保ち、未知のカテゴリは出ない。
func test_filter_by_category() -> void:
	var view := _view()
	assert_str(view.category()).is_equal(InformationText.DEFAULT_TAB)
	assert_int(view.render_rows()).is_equal(2)
	assert_array(view.displayed_titles()).is_equal(["A", "C"])
	assert_int(view.displayed_unread_count()).is_equal(1)
	view.set_category("event")
	assert_int(view.render_rows()).is_equal(1)
	assert_array(view.displayed_titles()).is_equal(["B"])
	assert_bool(view.has_no_entries()).is_false()


## 期待: "#n" とタイトルでの行の指定が効く。
func test_row_of() -> void:
	var view := _view()
	view.render_rows()
	assert_object(view.row_of("#1")).is_not_null()
	assert_object(view.row_of("C")).is_not_null()
	assert_object(view.row_of("#3")).is_null()
	assert_object(view.row_of("B")).is_null()


## 期待: mark_read で未読が減り、行の押下・タブの押下がシグナルで伝わる。
func test_mark_read_and_signals() -> void:
	var view := _view()
	view.render_rows()
	var pressed: Array = []
	view.row_pressed.connect(func(id: int) -> void: pressed.append(id))
	var tabs: Array = []
	view.tab_pressed.connect(func(code: String) -> void: tabs.append(code))
	assert_bool(view.mark_read(3)).is_true()
	assert_int(view.displayed_unread_count()).is_equal(0)
	assert_bool(view.mark_read(404)).is_false()
	view.row_of("#1").pressed_information.emit(3)
	assert_array(pressed).is_equal([3])
	view.tab_pressed.emit("event")
	assert_array(tabs).is_equal(["event"])


## 期待: render_rows のあとの mark_read で、行の未読表示と「重要」タブの「●」が実際に消える。
func test_mark_read_updates_row_and_tab() -> void:
	var box := VBoxContainer.new()
	var tabs := HBoxContainer.new()
	add_child(auto_free(box))
	add_child(auto_free(tabs))
	var view := InformationListView.new(box, tabs)
	view.build_tabs()
	var entries: Array[InformationEntry] = [_entry(3, "important", true, "A")]
	view.set_entries(entries)
	view.render_rows()
	var tab: Button = tabs.get_child(0)
	assert_bool(tab.text.contains(InformationText.UNREAD_MARK)).is_true()
	assert_bool(view.row_of("#1").is_unread).is_true()
	view.mark_read(3)
	assert_bool(tab.text.contains(InformationText.UNREAD_MARK)).is_false()
	assert_bool(view.row_of("#1").is_unread).is_false()


## 期待: render_rows を 2 回呼んでも旧行が残らない（行は表示件数だけ）。
func test_render_rows_twice_leaves_no_old_rows() -> void:
	var box := VBoxContainer.new()
	var tabs := HBoxContainer.new()
	add_child(auto_free(box))
	add_child(auto_free(tabs))
	var view := InformationListView.new(box, tabs)
	var entries: Array[InformationEntry] = [
		_entry(3, "important", true, "A"), _entry(1, "important", false, "C")
	]
	view.set_entries(entries)
	view.render_rows()
	view.render_rows()
	await get_tree().process_frame
	assert_int(box.get_child_count()).is_equal(2)

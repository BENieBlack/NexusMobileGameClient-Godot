## MailContentViewBuilder の単体テスト（client_design.md 5-4 の表の全行。8-1）。
extends GdUnitTestSuite

var _items: FakeMailboxRepositories.FakeItems
var _builder: MailContentViewBuilder


func before_test() -> void:
	_items = FakeMailboxRepositories.FakeItems.new()
	_builder = MailContentViewBuilder.new(_items)


func _view(type: String, id: String, labels: Dictionary = {}) -> MailContentView:
	return _builder.build_view(MailContent.new(type, id, 5), labels)


## 前提: item で mst_item が引ける（type つき）。期待: 名前は mst_item、絵は item・id、item_type が入る。
func test_item_found() -> void:
	_items.names = {"free_diamond": "無償ダイヤ"}
	_items.types = {"free_diamond": "currency"}
	var view := _view("item", "free_diamond")
	assert_str(view.name).is_equal("無償ダイヤ")
	assert_str(view.icon_type).is_equal("item")
	assert_str(view.icon_id).is_equal("free_diamond")
	assert_str(view.item_type).is_equal("currency")
	assert_int(view.amount).is_equal(5)


## 前提: item で引けない（null）・名前が空。期待: 「<ラベル> (ID:<id>)」。ラベルは一覧の表から。
func test_item_not_found_uses_label_with_id() -> void:
	var labels := {"item|x1": "アイテム"}
	assert_str(_view("item", "x1", labels).name).is_equal("アイテム (ID:x1)")
	_items.names = {"x1": ""}
	assert_str(_view("item", "x1", labels).name).is_equal("アイテム (ID:x1)")


## 前提: 通貨系（gold など）。期待: 絵は item に読み替え・id。名前は mst_item、引けなければラベルだけ。
func test_wallet_types() -> void:
	_items.names = {"gold": "ゴールド"}
	var found := _view("gold", "gold")
	assert_str(found.name).is_equal("ゴールド")
	assert_str(found.icon_type).is_equal("item")
	assert_str(found.icon_id).is_equal("gold")
	var fallback := _view("food", "food", {"food|food": "食料"})
	assert_str(fallback.name).is_equal("食料")
	assert_str(fallback.icon_type).is_equal("item")


## 前提: stamina・paid_diamond・unit・custom・未知。期待: ラベルだけ（マスターを引かない）・絵は元の type のまま。
## 落ちない。
func test_other_types_use_label_only() -> void:
	_items.names = {"1": "引いてはいけない"}
	for type in ["stamina", "paid_diamond", "unit", "equipment", "custom", "brand_new"]:
		var view := _view(type, "1", {"%s|1" % type: "ラベル"})
		assert_str(view.name).is_equal("ラベル")
		assert_str(view.icon_type).is_equal(type)
	assert_array(_items.asked).is_empty()


## 前提: ラベルの表に無い・空。期待: type の文字そのものを名前にする。
func test_label_falls_back_to_type() -> void:
	assert_str(_view("stamina", "").name).is_equal("stamina")
	assert_str(_view("brand_new", "9", {"brand_new|9": ""}).name).is_equal("brand_new")


## 前提: MstItemRepository が null・ID が空。期待: 落ちずに fallback。
func test_null_repository_and_empty_id() -> void:
	var builder := MailContentViewBuilder.new(null)
	var view := builder.build_view(MailContent.new("gold", "gold", 1), {})
	assert_str(view.name).is_equal("gold")
	_items.names = {"": "x"}
	assert_str(_view("item", "").name).is_equal("item (ID:)")
	assert_array(_items.asked).is_empty()


## 前提: 一覧の添付 2 通分。期待: (type, id) → ラベルの表ができ、空のラベルは入らない。
func test_label_table_of() -> void:
	var a := FakeMailboxRepositories.mail(
		1, true, [FakeMailboxRepositories.content("gold", "gold", 1, "ゴールド")]
	)
	var b := FakeMailboxRepositories.mail(
		2, true, [FakeMailboxRepositories.content("item", "x", 1, "")]
	)
	var table := MailContentViewBuilder.label_table_of([a, b])
	assert_str(table["gold|gold"]).is_equal("ゴールド")
	assert_bool(table.has("item|x")).is_false()


## 前提: 3 件。期待: 順序のまま 3 件の表示用の値（合算しない）。
func test_build_views_keeps_order() -> void:
	var contents: Array[MailContent] = [
		MailContent.new("gold", "gold", 5),
		MailContent.new("gold", "gold", 7),
		MailContent.new("stamina", "", 10),
	]
	var views := _builder.build_views(contents, {})
	assert_int(views.size()).is_equal(3)
	assert_int(views[1].amount).is_equal(7)
	assert_str(views[2].type).is_equal("stamina")

## MailFilter の単体テスト（有効な条件の判定と本文の組み立て。client_design.md 8-1）。
extends GdUnitTestSuite


## 前提: 何も指定しない。期待: 無効（is_active 偽）・本文は {}。
func test_empty_filter() -> void:
	var filter := MailFilter.new()
	assert_bool(filter.is_active()).is_false()
	assert_bool(filter.has_non_category_condition()).is_false()
	assert_dict(filter.to_body()).is_empty()


## 前提: カテゴリだけ。期待: 有効だが「一括に反映されない条件」ではない。本文は category だけ。
func test_category_only() -> void:
	var filter := MailFilter.new("reward")
	assert_bool(filter.is_active()).is_true()
	assert_bool(filter.has_non_category_condition()).is_false()
	assert_array(filter.to_body().keys()).contains_exactly(["category"])


## 前提: 優先度・未読のみ・ロック中のみをそれぞれ単独で指定。期待: どれも has_non_category_condition が真。
func test_non_category_conditions() -> void:
	for filter: MailFilter in [
		MailFilter.new("", "urgent"),
		MailFilter.new("", "", true),
		MailFilter.new("", "", false, true)
	]:
		assert_bool(filter.is_active()).is_true()
		assert_bool(filter.has_non_category_condition()).is_true()


## 前提: 全条件。期待: 本文に 4 つ入る。偽の only_* は入らない。
func test_full_body() -> void:
	var body := MailFilter.new("system", "normal", true, true).to_body()
	assert_str(body["category"]).is_equal("system")
	assert_str(body["priority"]).is_equal("normal")
	assert_bool(body["only_unread"]).is_true()
	assert_bool(body["only_locked"]).is_true()
	assert_int(MailFilter.CATEGORIES.size()).is_equal(7)
	assert_int(MailFilter.PRIORITIES.size()).is_equal(3)

## NotificationText（通知画面の文言・分類・日時・件数。client_design.md 1-3・1-5・8-1）の単体テスト。
## 翻訳移行（client-localization client_design.md 6 節 PR5）: 日本語の文字列を直接比較するのをやめ、
## TranslationServer.translate(key) の戻り値（ja ロケール）と比較する。ロケールはテスト間で共有される
## エンジンの状態なので、before_test で ja に固定し、after_test で元に戻す（mailbox_text_test.gd と同じ考え方）。
extends GdUnitTestSuite

var _saved_locale: String = ""


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	TranslationServer.set_locale(LocaleCode.DEFAULT)


func after_test() -> void:
	TranslationServer.set_locale(_saved_locale)


## 前提: 14 個の type。期待: 分類ごとのラベルと固定色（設計 1-3 の表）。
func test_labels_and_colors_for_known_types() -> void:
	var expected := {
		"friend_apply_received": ["notification.category.friend", "#3E8EF7"],
		"friend_apply_accepted": ["notification.category.friend", "#3E8EF7"],
		"guild_apply_received": ["notification.category.guild", "#F59E0B"],
		"guild_apply_accepted": ["notification.category.guild", "#F59E0B"],
		"guild_apply_rejected": ["notification.category.guild", "#F59E0B"],
		"guild_member_joined": ["notification.category.guild", "#F59E0B"],
		"guild_member_left": ["notification.category.guild", "#F59E0B"],
		"guild_level_up": ["notification.category.guild", "#F59E0B"],
		"mission_completed": ["notification.category.mission", "#14B8A6"],
		"mission_reward_ready": ["notification.category.mission", "#14B8A6"],
		"mailbox_received": ["notification.category.mailbox", "#A06BFF"],
		"login_bonus_ready": ["notification.category.system", "#6C757D"],
		"system_announcement": ["notification.category.system", "#6C757D"],
		"maintenance_notice": ["notification.category.system", "#6C757D"],
	}
	assert_int(expected.size()).is_equal(14)
	for type: String in expected:
		assert_str(NotificationText.type_label(type)).is_equal(
			TranslationServer.translate(str(expected[type][0]))
		)
		assert_object(NotificationText.type_color(type)).is_equal(Color(expected[type][1]))


## 前提: 未知・空の type。期待: ラベルは既定（notification.category.unknown）、色は灰（落ちない）。
func test_unknown_type_falls_back() -> void:
	for type in ["", "zzz"]:
		assert_str(NotificationText.type_label(type)).is_equal(
			TranslationServer.translate("notification.category.unknown")
		)
		assert_object(NotificationText.type_color(type)).is_equal(Color("#6C757D"))
		assert_str(NotificationText.type_group(type)).is_empty()


## 前提: 正常・T 区切り・空・短い・不正。期待: 月日と時刻を MM/DD HH:mm にする（時差は変換しない）。読めないものは空。
func test_format_datetime() -> void:
	assert_str(NotificationText.format_datetime("2026-12-05 21:30:00")).is_equal("12/05 21:30")
	assert_str(NotificationText.format_datetime("2026-12-05T09:05:00Z")).is_equal("12/05 09:05")
	assert_str(NotificationText.format_datetime("")).is_empty()
	assert_str(NotificationText.format_datetime("2026-12")).is_empty()
	assert_str(NotificationText.format_datetime("abc")).is_empty()
	assert_str(NotificationText.format_datetime("2026-12-05")).is_empty()


## 前提: 日時あり・なし。期待: 「分類｜日時」、読めないときは区切りごと省く。
func test_meta_line() -> void:
	var item := NotificationItem.new(1, "guild_level_up", "", "", false, "2026-12-05 21:30:00")
	assert_str(NotificationText.meta_line(item)).is_equal(
		TranslationServer.translate("notification.category.guild") + "｜12/05 21:30"
	)
	item.created_at = ""
	assert_str(NotificationText.meta_line(item)).is_equal(
		TranslationServer.translate("notification.category.guild")
	)
	item.type = "zzz"
	assert_str(NotificationText.meta_line(item)).is_equal(
		TranslationServer.translate("notification.category.unknown")
	)


## 前提: 負（分からない）・0・3・99・100・105。期待: 空・「未読はありません」・「未読 N 件」
## （N は 100 で切り捨て。「100+」にならない）。
func test_unread_text() -> void:
	assert_str(NotificationText.unread_text(-1)).is_empty()
	assert_str(NotificationText.unread_text(0)).is_equal(
		TranslationServer.translate("notification.list.unread_none")
	)
	assert_str(NotificationText.unread_text(3)).is_equal(
		TranslationServer.translate("notification.list.unread_count") % 3
	)
	assert_str(NotificationText.unread_text(99)).is_equal(
		TranslationServer.translate("notification.list.unread_count") % 99
	)
	assert_str(NotificationText.unread_text(100)).is_equal(
		TranslationServer.translate("notification.list.unread_count") % 100
	)
	assert_str(NotificationText.unread_text(105)).is_equal(
		TranslationServer.translate("notification.list.unread_count") % 100
	)


## 前提: タイトルが空・あり。期待: 空は既定文言（notification.list.no_title）。
func test_title_text() -> void:
	assert_str(NotificationText.title_text("")).is_equal(
		TranslationServer.translate("notification.list.no_title")
	)
	assert_str(NotificationText.title_text("a")).is_equal("a")


## 前提: 画面の固定文言（戻る・タイトル・すべて既読・更新中・読み込み中・再試行・空の一覧）。
## 期待: それぞれの翻訳キーの ja 訳と一致する（.tscn 側は翻訳キーを text に置き、エンジンの自動翻訳に任せる。
## ここでは NotificationText 側の関数が正しいキーを引くことだけを確かめる）。
func test_static_screen_texts() -> void:
	assert_str(NotificationText.back()).is_equal(
		TranslationServer.translate("notification.common.back")
	)
	assert_str(NotificationText.title()).is_equal(
		TranslationServer.translate("notification.list.title")
	)
	assert_str(NotificationText.read_all()).is_equal(
		TranslationServer.translate("notification.list.read_all")
	)
	assert_str(NotificationText.refreshing()).is_equal(
		TranslationServer.translate("notification.list.refreshing")
	)
	assert_str(NotificationText.loading()).is_equal(
		TranslationServer.translate("notification.list.loading")
	)
	assert_str(NotificationText.retry()).is_equal(
		TranslationServer.translate("notification.common.retry")
	)
	assert_str(NotificationText.empty()).is_equal(
		TranslationServer.translate("notification.list.empty")
	)

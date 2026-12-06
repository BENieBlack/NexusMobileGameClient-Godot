## NotificationText（通知画面の文言・分類・日時・件数。client_design.md 1-3・1-5・8-1）の単体テスト。
extends GdUnitTestSuite


## 前提: 14 個の type。期待: 分類ごとのラベルと固定色（設計 1-3 の表）。
func test_labels_and_colors_for_known_types() -> void:
	var expected := {
		"friend_apply_received": ["フレンド", "#3E8EF7"],
		"friend_apply_accepted": ["フレンド", "#3E8EF7"],
		"guild_apply_received": ["ギルド", "#F59E0B"],
		"guild_apply_accepted": ["ギルド", "#F59E0B"],
		"guild_apply_rejected": ["ギルド", "#F59E0B"],
		"guild_member_joined": ["ギルド", "#F59E0B"],
		"guild_member_left": ["ギルド", "#F59E0B"],
		"guild_level_up": ["ギルド", "#F59E0B"],
		"mission_completed": ["ミッション", "#14B8A6"],
		"mission_reward_ready": ["ミッション", "#14B8A6"],
		"mailbox_received": ["メール", "#A06BFF"],
		"login_bonus_ready": ["お知らせ", "#6C757D"],
		"system_announcement": ["お知らせ", "#6C757D"],
		"maintenance_notice": ["お知らせ", "#6C757D"],
	}
	assert_int(expected.size()).is_equal(14)
	for type: String in expected:
		assert_str(NotificationText.type_label(type)).is_equal(expected[type][0])
		assert_object(NotificationText.type_color(type)).is_equal(Color(expected[type][1]))


## 前提: 未知・空の type。期待: ラベルは「通知」、色は灰（落ちない）。
func test_unknown_type_falls_back() -> void:
	for type in ["", "zzz"]:
		assert_str(NotificationText.type_label(type)).is_equal("通知")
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
	assert_str(NotificationText.meta_line(item)).is_equal("ギルド｜12/05 21:30")
	item.created_at = ""
	assert_str(NotificationText.meta_line(item)).is_equal("ギルド")
	item.type = "zzz"
	assert_str(NotificationText.meta_line(item)).is_equal("通知")


## 前提: 負（分からない）・0・3・99・100・105。期待: 空・「未読はありません」・「未読 N 件」
## （N は 100 で切り捨て。「100+」にならない）。
func test_unread_text() -> void:
	assert_str(NotificationText.unread_text(-1)).is_empty()
	assert_str(NotificationText.unread_text(0)).is_equal("未読はありません")
	assert_str(NotificationText.unread_text(3)).is_equal("未読 3 件")
	assert_str(NotificationText.unread_text(99)).is_equal("未読 99 件")
	assert_str(NotificationText.unread_text(100)).is_equal("未読 100 件")
	assert_str(NotificationText.unread_text(105)).is_equal("未読 100 件")


## 前提: タイトルが空・あり。期待: 空は「（タイトルなし）」。
func test_title_text() -> void:
	assert_str(NotificationText.title_text("")).is_equal("（タイトルなし）")
	assert_str(NotificationText.title_text("a")).is_equal("a")

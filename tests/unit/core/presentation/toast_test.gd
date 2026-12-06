## Toast（表示だけ）のテスト。通信は持たない（Reverb は ReverbClient。tests/unit/contexts/notification/data/）。
## 確かめること: EventBus.toast_requested を受けてトーストを出すこと（ギルド宛の種別も含む）、キューの順。
extends GdUnitTestSuite

const TOAST_SCRIPT := "res://core/presentation/toast.gd"

var _toast: Node


func before_test() -> void:
	# オートロードの Toast とは別の Node として作る（UI を組む _ready だけ走る。通信はしない）
	_toast = auto_free(load(TOAST_SCRIPT).new())
	add_child(_toast)


## 前提: Toast の _ready が走った。期待: EventBus.toast_requested が show_toast につながっている
## （AppContext が中継した通知を、Toast が表示する経路）。
func test_subscribes_to_toast_requested() -> void:
	assert_bool(EventBus.toast_requested.is_connected(_toast.show_toast)).is_true()


## 前提: ギルド全員宛の通知の種別（guild_level_up）。操作: show_toast（toast_requested の受け手）。
## 期待: トーストが出て、その種別のアイコンと文言になる（個人宛と同じ表示。未読にはならない）。
func test_guild_notification_type_is_shown_with_its_icon() -> void:
	_toast.show_toast("g", "b", "guild_level_up")
	assert_bool(_toast._is_showing_toast).is_true()
	assert_str((_toast._icon_label as Label).text).is_equal("⬆️")
	assert_str((_toast._title_label as Label).text).is_equal("g")
	assert_str((_toast._body_label as Label).text).is_equal("b")


## 前提: 表示中に 2 件目を積む。期待: 1 件目が表示され、2 件目はキューで待つ（順に出す）。
## 種別が未知なら既定のアイコン。
func test_second_toast_waits_in_queue() -> void:
	_toast.show_toast("first", "b1", "unknown_type")
	_toast.show_toast("second", "b2", "mailbox_received")
	assert_str((_toast._title_label as Label).text).is_equal("first")
	assert_str((_toast._icon_label as Label).text).is_equal("🔔")
	assert_int(_toast._toast_queue.size()).is_equal(1)

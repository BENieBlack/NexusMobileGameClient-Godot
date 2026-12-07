## MailboxFilterBar（絞り込みの部品と条件。client_design.md 1-4）の単体テスト。
## 部品は本物のシーン（mailbox.tscn）から取る。UseCase は使わないので、シーンは setup 済みにせず、自分で FilterBar を組む。
extends GdUnitTestSuite

const SCENE := "res://contexts/mailbox/presentation/mailbox/mailbox.tscn"
const PRIORITY := "Margin/Root/FilterRow/PriorityButton"
const UNREAD_ONLY := "Margin/Root/FilterRow/UnreadOnlyButton"
const LOCKED_ONLY := "Margin/Root/FilterRow/LockedOnlyButton"

var _blocked: bool = false
var _changed: int = 0


func _bar() -> Array:
	# 画面は _ready で AppContext を使うので、ツリーに入れず、ノードだけ使う
	var screen: Node = auto_free(load(SCENE).instantiate())
	_blocked = false
	var bar := MailboxFilterBar.new()
	bar.setup(screen, func() -> bool: return _blocked)
	_changed = 0
	bar.changed.connect(func() -> void: _changed += 1)
	return [bar, screen]


## 前提: 通信中。期待: 優先度・未読のみ・ロック中のみを操作しても changed は出ず、条件は変わらず、見た目が条件に戻る。
func test_blocked_input_is_ignored_and_synced() -> void:
	var set_up := _bar()
	var bar: MailboxFilterBar = set_up[0]
	var screen: Node = set_up[1]
	_blocked = true
	var priority := screen.get_node(PRIORITY) as OptionButton
	priority.item_selected.emit(1)
	var unread := screen.get_node(UNREAD_ONLY) as Button
	unread.button_pressed = true
	var locked := screen.get_node(LOCKED_ONLY) as Button
	locked.button_pressed = true
	assert_int(_changed).is_equal(0)
	assert_bool(bar.filter.is_active()).is_false()
	assert_bool(unread.button_pressed).is_false()
	assert_bool(locked.button_pressed).is_false()
	assert_int(priority.selected).is_equal(0)


## 前提: 通信中でない。期待: 操作で条件が変わり、そのたびに changed が出る。
func test_input_changes_filter_and_emits() -> void:
	var set_up := _bar()
	var bar: MailboxFilterBar = set_up[0]
	var screen: Node = set_up[1]
	(screen.get_node(UNREAD_ONLY) as Button).button_pressed = true
	(screen.get_node(LOCKED_ONLY) as Button).button_pressed = true
	assert_int(_changed).is_equal(2)
	assert_bool(bar.filter.only_unread).is_true()
	assert_bool(bar.filter.only_locked).is_true()


## 前提: 条件を変えたあと。期待: reset() で新しい（解除済みの）MailFilter に替わり、見た目も戻り、changed は出ない。
func test_reset_clears_filter_without_emitting() -> void:
	var set_up := _bar()
	var bar: MailboxFilterBar = set_up[0]
	var screen: Node = set_up[1]
	(screen.get_node(UNREAD_ONLY) as Button).button_pressed = true
	var before := bar.filter
	_changed = 0
	bar.reset()
	assert_bool(bar.filter == before).is_false()
	assert_bool(bar.filter.is_active()).is_false()
	assert_bool((screen.get_node(UNREAD_ONLY) as Button).button_pressed).is_false()
	assert_int(_changed).is_equal(0)

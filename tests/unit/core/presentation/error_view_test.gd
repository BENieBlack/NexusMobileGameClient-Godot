## ErrorView の単体テスト（client_design.md 1-3「429 のカウントダウン」）。
##
## 確かめること: 秒が減る・0 で文が替わりボタンが有効になる・最新の予約だけが更新する・同じ AppError の再表示（3 状態）・
##   画面の破棄・隠れた・invalidate で止まる・整形 Callable・retry_after 無しは更新なし。
## 方法: Label と Button をシーンツリーに入れ、tick_seconds を短くして実際に待つ。後で必ず 1.0 へ戻す。
extends GdUnitTestSuite

# 実時間で数えるので、境界ぎりぎりを避けて刻みの中間（k + 0.5 刻み）で見る。刻みは 0.1 秒でフレームの揺れに余裕を取る
const TICK := 0.1

var _label: Label
var _button: Button


func before_test() -> void:
	ErrorView.tick_seconds = TICK
	_label = Label.new()
	_button = Button.new()
	add_child(_label)
	add_child(_button)


func after_test() -> void:
	# 他のテストの待ちを巻き込まないよう、必ず元に戻す
	ErrorView.tick_seconds = 1.0
	for node in [_label, _button]:
		if is_instance_valid(node):
			node.queue_free()


func _limited(seconds: int) -> AppError:
	var error := AppError.new(AppError.Kind.RATE_LIMITED)
	error.retry_after = seconds
	return error


## tick を n 回ぶん待つ。境界を避けるため、n は 1.5・2.5 のように刻みの中間にする。
func _wait_ticks(n: float) -> void:
	await await_millis(int(TICK * 1000.0 * n))


## 前提: retry_after 3。期待: 最初は 3 でボタン無効、数えて 0 の文に替わり、同時にボタンが有効になる。
func test_counts_down_and_unlocks_at_zero() -> void:
	ErrorView.show_error(_label, _button, _limited(3))
	assert_str(_label.text).contains("あと約 3 秒後")
	assert_bool(_button.visible).is_true()
	assert_bool(_button.disabled).is_true()
	await _wait_ticks(1.5)
	assert_str(_label.text).contains("あと約 2 秒後")
	await _wait_ticks(1.0)
	assert_str(_label.text).contains("あと約 1 秒後")
	assert_bool(_button.disabled).is_true()
	await _wait_ticks(1.0)
	assert_str(_label.text).is_equal("アクセスが集中しています。もう一度お試しください")
	assert_bool(_button.disabled).is_false()


## 前提: 429 のあとに別の AppError（429・非 429）で表示する。期待: 先の予約は文もボタンも触らず、後の文が残る。
func test_latest_reservation_wins() -> void:
	ErrorView.show_error(_label, _button, _limited(3))
	ErrorView.show_error(_label, _button, AppError.new(AppError.Kind.NETWORK))
	var network := _label.text
	await _wait_ticks(4.5)
	assert_str(_label.text).is_equal(network)
	assert_bool(_button.disabled).is_false()
	ErrorView.show_error(_label, _button, _limited(20))
	ErrorView.show_error(_label, _button, _limited(2))
	await _wait_ticks(4.5)
	# 先の 20 秒の予約が動いていれば 19 などになっている。後の 2 秒の予約だけが 0 まで数える
	assert_str(_label.text).contains("もう一度")
	assert_bool(_button.disabled).is_false()


## 前提: 動作中の同じ AppError を再表示する。期待: 数え直さず・文を巻き戻さず・無効化を延ばさない。
func test_same_error_while_running_is_noop() -> void:
	var error := _limited(3)
	ErrorView.show_error(_label, _button, error)
	await _wait_ticks(1.5)
	var before := _label.text
	assert_str(before).contains("あと約 2 秒後")
	ErrorView.show_error(_label, _button, error)
	assert_str(_label.text).is_equal(before)
	# 数え直していれば 3 秒目の文が出て、まだ無効のはず。数え直さないので、最初から数えて 3.5 刻みで 0
	await _wait_ticks(2.0)
	assert_str(_label.text).contains("もう一度")
	assert_bool(_button.disabled).is_false()


## 前提: 0 まで数え終えた同じ AppError を再表示する。期待: 0 の文のまま・ボタンは有効のまま（再開しない）。
func test_same_error_after_finished_is_noop() -> void:
	var error := _limited(1)
	ErrorView.show_error(_label, _button, error)
	await _wait_ticks(2.5)
	assert_bool(_button.disabled).is_false()
	var done := _label.text
	ErrorView.show_error(_label, _button, error)
	assert_str(_label.text).is_equal(done)
	assert_bool(_button.disabled).is_false()
	await _wait_ticks(2.5)
	assert_str(_label.text).is_equal(done)


## 前提: 同じインスタンスで、hide_retry のあと・invalidate のあとに show_error する。
## 期待: どちらも通常どおり数え直す（0 まで数え終え、終了済みの再表示と区別できる）。
func test_redisplay_after_reset_counts_again() -> void:
	var error := _limited(2)
	ErrorView.show_error(_label, _button, error)
	await _wait_ticks(2.5)
	assert_bool(_button.disabled).is_false()
	# 終了済みでも hide_retry のあとは数え直す
	ErrorView.hide_retry(_button)
	ErrorView.show_error(_label, _button, error)
	assert_str(_label.text).contains("あと約 2 秒後")
	assert_bool(_button.disabled).is_true()
	await _wait_ticks(2.5)
	assert_bool(_button.disabled).is_false()
	# invalidate のあと（同じインスタンス）
	ErrorView.invalidate(_button)
	ErrorView.show_error(_label, _button, error)
	assert_str(_label.text).contains("あと約 2 秒後")
	assert_bool(_button.disabled).is_true()
	await _wait_ticks(2.5)
	assert_bool(_button.disabled).is_false()
	# 別インスタンス
	ErrorView.show_error(_label, _button, _limited(2))
	assert_str(_label.text).contains("あと約 2 秒後")
	assert_bool(_button.disabled).is_true()


## 前提: 木に入った Label・Button で数え始め、Button を木から外す／解放する。
## 期待: 1 刻み以上待っても落ちず、文もボタンの状態も書かれない。
func test_free_or_detach_stops_safely() -> void:
	ErrorView.show_error(_label, _button, _limited(3))
	var before := _label.text
	remove_child(_button)
	await _wait_ticks(1.5)
	assert_str(_label.text).is_equal(before)
	assert_bool(_button.disabled).is_true()
	add_child(_button)
	var other: Label = auto_free(Label.new())
	add_child(other)
	ErrorView.show_error(other, _button, _limited(3))
	var other_before := other.text
	_button.queue_free()
	await _wait_ticks(1.5)
	assert_bool(is_instance_valid(_button)).is_false()
	assert_str(other.text).is_equal(other_before)
	# ラベルだけ解放された場合も落ちない
	var button2: Button = auto_free(Button.new())
	add_child(button2)
	var gone := Label.new()
	add_child(gone)
	ErrorView.show_error(gone, button2, _limited(2))
	gone.queue_free()
	await _wait_ticks(1.5)
	assert_bool(button2.disabled).is_true()


## 前提: 数えている間に hide_retry。期待: 文は変わらず、ボタンは有効のまま。再度 show_error すると新しい予約で動く。
func test_hidden_button_stops_and_can_restart() -> void:
	ErrorView.show_error(_label, _button, _limited(3))
	ErrorView.hide_retry(_button)
	var before := _label.text
	await _wait_ticks(2.5)
	assert_str(_label.text).is_equal(before)
	assert_bool(_button.disabled).is_false()
	assert_bool(_button.visible).is_false()
	ErrorView.show_error(_label, _button, _limited(1))
	assert_bool(_button.disabled).is_true()
	await _wait_ticks(1.5)
	assert_bool(_button.disabled).is_false()


## 前提: 数えている間に invalidate して別の文を書く。期待: 文もボタンも触られない。
func test_invalidate_stops_countdown() -> void:
	ErrorView.show_error(_label, _button, _limited(3))
	ErrorView.invalidate(_button)
	_label.text = "別の文"
	await _wait_ticks(3.5)
	assert_str(_label.text).is_equal("別の文")
	assert_bool(_button.disabled).is_true()


## 前提: 整形 Callable（「。」のあとに改行）を渡す。期待: 最初の文も毎秒の文も整形を通る。
func test_format_applies_to_every_text() -> void:
	var format := func(text: String) -> String: return text.replace("。", "。\n")
	ErrorView.show_error(_label, _button, _limited(3), format)
	assert_str(_label.text).contains("。\nあと約 3 秒後")
	await _wait_ticks(1.5)
	assert_str(_label.text).contains("。\nあと約 2 秒後")
	assert_str(_label.text).not_contains("\n\n")


## 前提: retry_after が無い・0 の 429。期待: 更新を走らせず、ボタンは即有効。
func test_without_retry_after_no_countdown() -> void:
	var error := AppError.new(AppError.Kind.RATE_LIMITED)
	ErrorView.show_error(_label, _button, error)
	assert_str(_label.text).contains("しばらくしてから")
	assert_bool(_button.disabled).is_false()
	await _wait_ticks(1.5)
	assert_str(_label.text).contains("しばらくしてから")


## 前提: 429 のカウントダウン中に hide_retry し、別の文を直接書く（agreement・login_bonus の SESSION_EXPIRED の枝と同じ手順）。
## 期待: 古いカウントダウンが、その文を上書きしない。
func test_hide_retry_then_direct_text_is_not_overwritten() -> void:
	ErrorView.show_error(_label, _button, _limited(3))
	ErrorView.hide_retry(_button)
	_label.text = "ログイン情報が無効になりました"
	await _wait_ticks(3.5)
	assert_str(_label.text).is_equal("ログイン情報が無効になりました")

## ErrorView の単体テスト（client_design.md 1-3「429 のカウントダウン」）。
##
## 確かめること: 秒が減る・0 で文が替わりボタンが有効になる・最新の予約だけが更新する・同じ AppError の再表示（3 状態）・
##   画面の破棄・隠れた・invalidate で止まる・整形 Callable・retry_after 無しは更新なし。
## 方法: Label と Button をシーンツリーに入れ、show_error の引数 tick_seconds を短くして実際に待つ（static の状態は無い）。
extends GdUnitTestSuite

# 実時間で数えるので、境界ぎりぎりを避けて刻みの中間（k + 0.5 刻み）で見る。刻みは 0.1 秒でフレームの揺れに余裕を取る
const TICK := 0.1

var _label: Label
var _button: Button
## app_error_shown に接続した受け手（after_test で外す）
var _receivers: Array[Callable] = []

var _saved_locale: String = ""


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	TranslationServer.set_locale(LocaleCode.DEFAULT)
	_label = Label.new()
	_button = Button.new()
	add_child(_label)
	add_child(_button)


func after_test() -> void:
	TranslationServer.set_locale(_saved_locale)
	for receiver in _receivers:
		EventBus.app_error_shown.disconnect(receiver)
	_receivers.clear()
	for node in [_label, _button]:
		if is_instance_valid(node):
			node.queue_free()


func _limited(seconds: int) -> AppError:
	var error := AppError.new(AppError.Kind.RATE_LIMITED)
	error.retry_after = seconds
	return error


## 前提: 2 組の Label・Button に、別インスタンスの 429（_limited(2) と _limited(5)）を出す。
## 期待: 予約は別の参照で、短い方だけが先に有効になる（ボタンごとに独立して数える）。
func test_reservations_are_per_button() -> void:
	var button2: Button = auto_free(Button.new())
	var label2: Label = auto_free(Label.new())
	add_child(label2)
	add_child(button2)
	ErrorView.show_error(_label, _button, _limited(2), Callable(), TICK)
	ErrorView.show_error(label2, button2, _limited(5), Callable(), TICK)
	await _wait_ticks(2.5)
	assert_bool(_button.disabled).is_false()
	assert_bool(button2.disabled).is_true()
	var token1: Object = _button.get_meta(ErrorView.LOCK_TOKEN_META)
	var token2: Object = button2.get_meta(ErrorView.LOCK_TOKEN_META)
	assert_object(token1).is_not_same(token2)


## tick を n 回ぶん待つ。境界を避けるため、n は 1.5・2.5 のように刻みの中間にする。
func _wait_ticks(n: float) -> void:
	await await_millis(int(TICK * 1000.0 * n))


## 前提: retry_after 3。期待: 最初は 3 でボタン無効、数えて 0 の文に替わり、同時にボタンが有効になる。
func test_counts_down_and_unlocks_at_zero() -> void:
	ErrorView.show_error(_label, _button, _limited(3), Callable(), TICK)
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
	ErrorView.show_error(_label, _button, _limited(3), Callable(), TICK)
	ErrorView.show_error(_label, _button, AppError.new(AppError.Kind.NETWORK), Callable(), TICK)
	var network := _label.text
	await _wait_ticks(4.5)
	assert_str(_label.text).is_equal(network)
	assert_bool(_button.disabled).is_false()
	ErrorView.show_error(_label, _button, _limited(20), Callable(), TICK)
	ErrorView.show_error(_label, _button, _limited(2), Callable(), TICK)
	await _wait_ticks(4.5)
	# 先の 20 秒の予約が動いていれば 19 などになっている。後の 2 秒の予約だけが 0 まで数える
	assert_str(_label.text).contains("もう一度")
	assert_bool(_button.disabled).is_false()


## 前提: 動作中の同じ AppError を再表示する。期待: 数え直さず・文を巻き戻さず・無効化を延ばさない。
func test_same_error_while_running_is_noop() -> void:
	var error := _limited(3)
	ErrorView.show_error(_label, _button, error, Callable(), TICK)
	await _wait_ticks(1.5)
	var before := _label.text
	assert_str(before).contains("あと約 2 秒後")
	ErrorView.show_error(_label, _button, error, Callable(), TICK)
	assert_str(_label.text).is_equal(before)
	# 数え直していれば 3 秒目の文が出て、まだ無効のはず。数え直さないので、最初から数えて 3.5 刻みで 0
	await _wait_ticks(2.0)
	assert_str(_label.text).contains("もう一度")
	assert_bool(_button.disabled).is_false()


## 前提: 0 まで数え終えた同じ AppError を再表示する。期待: 0 の文のまま・ボタンは有効のまま（再開しない）。
func test_same_error_after_finished_is_noop() -> void:
	var error := _limited(1)
	ErrorView.show_error(_label, _button, error, Callable(), TICK)
	await _wait_ticks(2.5)
	assert_bool(_button.disabled).is_false()
	var done := _label.text
	ErrorView.show_error(_label, _button, error, Callable(), TICK)
	assert_str(_label.text).is_equal(done)
	assert_bool(_button.disabled).is_false()
	await _wait_ticks(2.5)
	assert_str(_label.text).is_equal(done)


## 前提: 同じインスタンスで、hide_retry のあと・invalidate のあとに show_error する。
## 期待: どちらも通常どおり数え直す（0 まで数え終え、終了済みの再表示と区別できる）。
func test_redisplay_after_reset_counts_again() -> void:
	var error := _limited(2)
	ErrorView.show_error(_label, _button, error, Callable(), TICK)
	await _wait_ticks(2.5)
	assert_bool(_button.disabled).is_false()
	# 終了済みでも hide_retry のあとは数え直す
	ErrorView.hide_retry(_button)
	ErrorView.show_error(_label, _button, error, Callable(), TICK)
	assert_str(_label.text).contains("あと約 2 秒後")
	assert_bool(_button.disabled).is_true()
	await _wait_ticks(2.5)
	assert_bool(_button.disabled).is_false()
	# invalidate のあと（同じインスタンス）
	ErrorView.invalidate(_button)
	ErrorView.show_error(_label, _button, error, Callable(), TICK)
	assert_str(_label.text).contains("あと約 2 秒後")
	assert_bool(_button.disabled).is_true()
	await _wait_ticks(2.5)
	assert_bool(_button.disabled).is_false()
	# 別インスタンス
	ErrorView.show_error(_label, _button, _limited(2), Callable(), TICK)
	assert_str(_label.text).contains("あと約 2 秒後")
	assert_bool(_button.disabled).is_true()


## 前提: 木に入った Label・Button で数え始め、Button を木から外す／解放する。
## 期待: 1 刻み以上待っても落ちず、文もボタンの状態も書かれない。
func test_free_or_detach_stops_safely() -> void:
	ErrorView.show_error(_label, _button, _limited(3), Callable(), TICK)
	var before := _label.text
	remove_child(_button)
	await _wait_ticks(1.5)
	assert_str(_label.text).is_equal(before)
	assert_bool(_button.disabled).is_true()
	add_child(_button)
	var other: Label = auto_free(Label.new())
	add_child(other)
	ErrorView.show_error(other, _button, _limited(3), Callable(), TICK)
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
	ErrorView.show_error(gone, button2, _limited(2), Callable(), TICK)
	gone.queue_free()
	await _wait_ticks(1.5)
	assert_bool(button2.disabled).is_true()


## 前提: 数えている間に hide_retry。期待: 文は変わらず、ボタンは有効のまま。再度 show_error すると新しい予約で動く。
func test_hidden_button_stops_and_can_restart() -> void:
	ErrorView.show_error(_label, _button, _limited(3), Callable(), TICK)
	ErrorView.hide_retry(_button)
	var before := _label.text
	await _wait_ticks(2.5)
	assert_str(_label.text).is_equal(before)
	assert_bool(_button.disabled).is_false()
	assert_bool(_button.visible).is_false()
	ErrorView.show_error(_label, _button, _limited(1), Callable(), TICK)
	assert_bool(_button.disabled).is_true()
	await _wait_ticks(1.5)
	assert_bool(_button.disabled).is_false()


## 前提: 数えている間に invalidate して別の文を書く。期待: 文もボタンも触られない。
func test_invalidate_stops_countdown() -> void:
	ErrorView.show_error(_label, _button, _limited(3), Callable(), TICK)
	ErrorView.invalidate(_button)
	_label.text = "別の文"
	await _wait_ticks(3.5)
	assert_str(_label.text).is_equal("別の文")
	assert_bool(_button.disabled).is_true()


## 前提: 整形 Callable（「。」のあとに改行）を渡す。期待: 最初の文も毎秒の文も整形を通る。
func test_format_applies_to_every_text() -> void:
	var format := func(text: String) -> String: return text.replace("。", "。\n")
	ErrorView.show_error(_label, _button, _limited(3), format, TICK)
	assert_str(_label.text).contains("。\nあと約 3 秒後")
	await _wait_ticks(1.5)
	assert_str(_label.text).contains("。\nあと約 2 秒後")
	assert_str(_label.text).not_contains("\n\n")


## 前提: retry_after が無い・0 の 429。期待: 更新を走らせず、ボタンは即有効。
func test_without_retry_after_no_countdown() -> void:
	var error := AppError.new(AppError.Kind.RATE_LIMITED)
	ErrorView.show_error(_label, _button, error, Callable(), TICK)
	assert_str(_label.text).contains("しばらくしてから")
	assert_bool(_button.disabled).is_false()
	await _wait_ticks(1.5)
	assert_str(_label.text).contains("しばらくしてから")


## 前提: 429 のカウントダウン中に hide_retry し、別の文を直接書く（agreement・login_bonus の SESSION_EXPIRED の枝と同じ手順）。
## 期待: 古いカウントダウンが、その文を上書きしない。
func test_hide_retry_then_direct_text_is_not_overwritten() -> void:
	ErrorView.show_error(_label, _button, _limited(3), Callable(), TICK)
	ErrorView.hide_retry(_button)
	_label.text = "ログイン情報が無効になりました"
	await _wait_ticks(3.5)
	assert_str(_label.text).is_equal("ログイン情報が無効になりました")


# --- app_error_shown（EventBus への通知。受け手の無い出し手だけの確認） ---


## app_error_shown を受けて [error, anchor] を溜める。呼び出し側が after で外す。
func _record_shown() -> Array:
	var shown: Array = []
	var receiver := func(error: AppError, anchor: Node) -> void: shown.append([error, anchor])
	EventBus.app_error_shown.connect(receiver)
	_receivers.append(receiver)
	return shown


## 前提: 受け手あり。操作: SERVER_ERROR を show_error。期待: error と label を載せて 1 回出る。文言は従来どおり。
func test_show_error_emits_app_error_shown() -> void:
	var shown := _record_shown()
	var error := AppError.new(AppError.Kind.SERVER_ERROR)
	ErrorView.show_error(_label, _button, error)
	assert_int(shown.size()).is_equal(1)
	assert_object(shown[0][0]).is_same(error)
	assert_object(shown[0][1]).is_same(_label)
	assert_str(_label.text).is_equal(ErrorMessages.text(error))


## 前提: 同じ SERVER_ERROR の再表示（LockState は NONE のまま）。期待: 弾かれず、再表示のたびに出る。
func test_show_error_emits_again_for_same_non_rate_limited_error() -> void:
	var shown := _record_shown()
	var error := AppError.new(AppError.Kind.SERVER_ERROR)
	ErrorView.show_error(_label, _button, error)
	ErrorView.show_error(_label, _button, error)
	assert_int(shown.size()).is_equal(2)


## 前提: 429 の動作中・終了済みに同じ AppError を再表示。期待: 何も触らないので出さない。別の AppError なら出る。
func test_show_error_does_not_emit_for_running_or_finished_rate_limit() -> void:
	var shown := _record_shown()
	var error := _limited(1)
	ErrorView.show_error(_label, _button, error, Callable(), TICK)
	assert_int(shown.size()).is_equal(1)
	ErrorView.show_error(_label, _button, error, Callable(), TICK)
	assert_int(shown.size()).is_equal(1)
	await _wait_ticks(1.5)
	ErrorView.show_error(_label, _button, error, Callable(), TICK)
	assert_int(shown.size()).is_equal(1)
	ErrorView.show_error(_label, _button, _limited(1), Callable(), TICK)
	assert_int(shown.size()).is_equal(2)


## 前提: 受け手あり。操作: announce。期待: シグナルだけ出し、ラベル・ボタンの文字・状態に触れない。null は出さない。
func test_announce_only_emits() -> void:
	var shown := _record_shown()
	var error := AppError.new(AppError.Kind.SERVER_ERROR)
	_label.text = "既存の文"
	ErrorView.announce(error, _label)
	assert_int(shown.size()).is_equal(1)
	assert_object(shown[0][0]).is_same(error)
	assert_object(shown[0][1]).is_same(_label)
	assert_str(_label.text).is_equal("既存の文")
	assert_bool(_button.visible).is_true()
	ErrorView.announce(null, _label)
	assert_int(shown.size()).is_equal(1)

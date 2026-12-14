## LoginBonusReceiveFlow（受け取りボタンの置き場と押したあとの流れ。client_design.md 3-2・3-4）の単体テスト。
## 画面（presenter）を作らず、本物のノード 3 つ・本物の UseCase・偽の API（ScriptedCalendar）で確かめる。
## 画面全体の振る舞いは login_bonus_receive_test・login_bonus_receive_result_test。
## 翻訳移行（client-localization client_design.md 6 節 PR6）: ボタンの文言を直接比較するのをやめ、
## LoginBonusText（TranslationServer.translate(key) の戻り値。ja ロケール）と比較する。ロケールはテスト間で
## 共有されるエンジンの状態なので、before_test で ja に固定し、after_test で元に戻す
## （mailbox_text_test.gd・2-9 節と同じ考え方）。
extends GdUnitTestSuite

const FX := preload("res://tests/unit/contexts/login/presentation/login_bonus_screen_fixtures.gd")

var _calendar: LoginBonusScreenFixtures.ScriptedCalendar
var _flow: LoginBonusReceiveFlow
var _host: Node
var _slot: VBoxContainer
var _button: Button
var _message: Label
var _leaving: bool = false
var _title_calls: int = 0
var _succeeded: Array[ReceiveVipLoginBonusResult] = []
var _refreshed: Array[LoginBonusStageMasters] = []
var _saved_locale: String = ""


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	TranslationServer.set_locale(LocaleCode.DEFAULT)
	_calendar = LoginBonusScreenFixtures.ScriptedCalendar.new()
	_leaving = false
	_title_calls = 0
	_succeeded = []
	_refreshed = []
	_host = auto_free(Node.new())
	add_child(_host)
	_slot = VBoxContainer.new()
	_button = Button.new()
	_message = Label.new()
	# シーンと同じく、メッセージは最初は隠す
	_message.visible = false
	_slot.add_child(_button)
	_slot.add_child(_message)
	_host.add_child(_slot)
	var repository := LocalLoginBonusStateRepository.new()
	var receive := ReceiveVipLoginBonusUseCase.new(
		_calendar, repository, ApplyUpdatedResourcesUseCase.new(LocalPlayerRepository.new())
	)
	_flow = LoginBonusReceiveFlow.new()
	_flow.setup(
		_host,
		_slot,
		_button,
		_message,
		receive,
		FetchLoginBonusCalendarsUseCase.new(_calendar, repository),
		FX.FakePrepare.new(FX.masters(), repository),
		func() -> bool: return _leaving,
		_go_title
	)
	_flow.succeeded.connect(func(r: ReceiveVipLoginBonusResult) -> void: _succeeded.append(r))
	_flow.refreshed.connect(func(m: LoginBonusStageMasters) -> void: _refreshed.append(m))


func after_test() -> void:
	TranslationServer.set_locale(_saved_locale)


func _go_title() -> void:
	_title_calls += 1


func _press() -> void:
	_button.pressed.emit()
	await get_tree().process_frame


## 前提: 表示値が偽。期待: 枠もボタンも出ない。押しても送らない。
func test_hidden_offer_shows_nothing_and_does_not_send() -> void:
	_flow.show_offer(ReceiveOffer.new(false))
	assert_bool(_slot.visible).is_false()
	assert_bool(_button.visible).is_false()
	await _press()
	assert_int(_calendar.receive_calls.size()).is_equal(0)


## 前提: 表示値が真。期待: 「受け取る」のボタンが出る。読み込み中の隠しで枠が消える。
func test_offer_shows_button_and_loading_hides_slot() -> void:
	_flow.show_offer(ReceiveOffer.new(true, "v1"))
	assert_bool(_button.visible).is_true()
	assert_str(_button.text).is_equal(LoginBonusText.receive())
	_flow.hide_for_loading()
	assert_bool(_slot.visible).is_false()


## 前提: 成功。期待: succeeded が 1 回・メッセージなし・受け取り中でない。次の送信は新しいキー。
func test_success_emits_and_next_send_uses_new_key() -> void:
	_calendar.receive_results = [FX.received(), FX.received()]
	_flow.show_offer(ReceiveOffer.new(true, "v1"))
	await _press()
	assert_int(_succeeded.size()).is_equal(1)
	assert_bool(_flow.is_receiving).is_false()
	# 成功・取り直しのあとは presenter が render でボタンの表示値を渡し直す（ここでは同じ値を渡す）
	_flow.show_offer(ReceiveOffer.new(true, "v1"))
	await _press()
	assert_int(_calendar.receive_calls.size()).is_equal(2)
	assert_bool(_calendar.receive_calls[0]["key"] != _calendar.receive_calls[1]["key"]).is_true()


## 前提: 通信断のあとの再送。期待: エラー文が出てボタンが戻り、再送は同じキー。
func test_network_failure_keeps_key() -> void:
	_calendar.receive_results = [FX.failed_receive(AppError.Kind.NETWORK), FX.received()]
	_flow.show_offer(ReceiveOffer.new(true, "v1"))
	await _press()
	assert_bool(_message.visible).is_true()
	assert_str(_message.text).is_equal(ErrorMessages.text(AppError.new(AppError.Kind.NETWORK)))
	assert_bool(_button.visible).is_true()
	assert_bool(_button.disabled).is_false()
	await _press()
	assert_str(_calendar.receive_calls[1]["key"]).is_equal(_calendar.receive_calls[0]["key"])


## 前提: 業務エラー 26001 のあと list を取り直せる。期待: refreshed が 1 回・次の送信は新しいキー。
func test_business_error_refreshes_with_new_key() -> void:
	_calendar.receive_results = [FX.failed_receive(AppError.Kind.BUSINESS, 26001), FX.received()]
	_calendar.fetch_results = [FX.fetched(FX.offer_calendars(true))]
	_flow.show_offer(ReceiveOffer.new(true, "v1"))
	await _press()
	assert_int(_refreshed.size()).is_equal(1)
	assert_int(_calendar.fetch_count).is_equal(1)
	assert_bool(_flow.is_receiving).is_false()
	# 成功・取り直しのあとは presenter が render でボタンの表示値を渡し直す（ここでは同じ値を渡す）
	_flow.show_offer(ReceiveOffer.new(true, "v1"))
	await _press()
	assert_bool(_calendar.receive_calls[0]["key"] != _calendar.receive_calls[1]["key"]).is_true()


## 前提: 業務エラーの取り直しも失敗。期待: ボタンを消してエラー文。refreshed は出ない。
func test_business_error_then_fetch_failure_hides_button() -> void:
	_calendar.receive_results = [FX.failed_receive(AppError.Kind.BUSINESS, 26001)]
	_calendar.fetch_results = [FX.failed_fetch(AppError.Kind.NETWORK)]
	_flow.show_offer(ReceiveOffer.new(true, "v1"))
	await _press()
	assert_int(_refreshed.size()).is_equal(0)
	assert_bool(_button.visible).is_false()
	assert_bool(_message.visible).is_true()
	assert_str(_message.text).is_not_empty()


## 前提: 業務エラーの取り直しが失敗。期待: ErrorView を通らない枝でも app_error_shown が 1 回出る（anchor は文のラベル）。
## セッション切れの取り直し失敗では出さない（対象外）。
func test_refresh_failure_announces_error() -> void:
	var shown: Array = []
	var receiver := func(error: AppError, anchor: Node) -> void: shown.append([error, anchor])
	EventBus.app_error_shown.connect(receiver)
	_calendar.receive_results = [FX.failed_receive(AppError.Kind.BUSINESS, 26001)]
	_calendar.fetch_results = [FX.failed_fetch(AppError.Kind.SERVER_ERROR)]
	_flow.show_offer(ReceiveOffer.new(true, "v1"))
	await _press()
	EventBus.app_error_shown.disconnect(receiver)
	assert_int(shown.size()).is_equal(1)
	assert_int((shown[0][0] as AppError).kind).is_equal(AppError.Kind.SERVER_ERROR)
	assert_object(shown[0][1]).is_same(_message)


## 前提: SESSION_EXPIRED。期待: ボタンを消して文を出し、go_title を 1 回呼ぶ。
func test_session_expired_calls_go_title() -> void:
	_calendar.receive_results = [FX.failed_receive(AppError.Kind.SESSION_EXPIRED)]
	_flow.show_offer(ReceiveOffer.new(true, "v1"))
	await _press()
	assert_int(_title_calls).is_equal(1)
	assert_bool(_button.visible).is_false()
	assert_bool(_message.visible).is_true()
	assert_str(_message.text).is_not_empty()


## 前提: 離れる途中（is_leaving が真）。期待: 押しても送らない。
func test_leaving_blocks_press() -> void:
	_flow.show_offer(ReceiveOffer.new(true, "v1"))
	_leaving = true
	await _press()
	assert_int(_calendar.receive_calls.size()).is_equal(0)


## 前提: 受け取りの応答を止めておく。期待: 受け取り中に再度押しても送信は 1 回だけ。応答後に succeeded が 1 回。
func test_press_while_receiving_sends_once() -> void:
	var gate := FX.GateSource.new()
	_calendar.receive_gate = gate.opened
	_calendar.receive_results = [FX.received()]
	_flow.show_offer(ReceiveOffer.new(true, "v1"))
	_button.pressed.emit()
	assert_bool(_flow.is_receiving).is_true()
	assert_str(_button.text).is_equal(LoginBonusText.receiving())
	_button.pressed.emit()
	assert_int(_calendar.receive_calls.size()).is_equal(1)
	gate.opened.emit()
	await get_tree().process_frame
	assert_int(_succeeded.size()).is_equal(1)


## 前提: 業務エラーの取り直し（list）が SESSION_EXPIRED。期待: go_title が 1 回・ボタンを消して文・refreshed は出ない。
func test_session_expired_during_refresh_calls_go_title() -> void:
	_calendar.receive_results = [FX.failed_receive(AppError.Kind.BUSINESS, 26001)]
	_calendar.fetch_results = [FX.failed_fetch(AppError.Kind.SESSION_EXPIRED)]
	_flow.show_offer(ReceiveOffer.new(true, "v1"))
	await _press()
	assert_int(_title_calls).is_equal(1)
	assert_int(_refreshed.size()).is_equal(0)
	assert_bool(_button.visible).is_false()
	assert_str(_message.text).is_not_empty()


## 前提: 受け取りの応答待ちの間に離れる（is_leaving が真）。期待: 応答が来ても emit せず、表示も触らない。
func test_leaving_during_receive_emits_nothing() -> void:
	var gate := FX.GateSource.new()
	_calendar.receive_gate = gate.opened
	_calendar.receive_results = [FX.received()]
	_flow.show_offer(ReceiveOffer.new(true, "v1"))
	_button.pressed.emit()
	_leaving = true
	gate.opened.emit()
	await get_tree().process_frame
	assert_int(_succeeded.size()).is_equal(0)
	assert_bool(_flow.is_receiving).is_true()


## 前提: 受け取りの応答待ちの間に host が解放される。期待: 落ちず、emit しない。
func test_freed_host_during_receive_emits_nothing() -> void:
	var gate := FX.GateSource.new()
	_calendar.receive_gate = gate.opened
	_calendar.receive_results = [FX.received()]
	_flow.show_offer(ReceiveOffer.new(true, "v1"))
	_button.pressed.emit()
	_host.free()
	gate.opened.emit()
	await get_tree().process_frame
	assert_int(_succeeded.size()).is_equal(0)
	assert_int(_title_calls).is_equal(0)


## 前提: 取り直しの待ちの間に離れる。期待: refreshed を出さない。
func test_leaving_during_refresh_emits_nothing() -> void:
	var gate := FX.GateSource.new()
	_calendar.receive_results = [FX.failed_receive(AppError.Kind.BUSINESS, 26001)]
	_calendar.fetch_gate = gate.opened
	_calendar.fetch_results = [FX.fetched(FX.offer_calendars(true))]
	_flow.show_offer(ReceiveOffer.new(true, "v1"))
	_button.pressed.emit()
	await get_tree().process_frame
	_leaving = true
	gate.opened.emit()
	await get_tree().process_frame
	assert_int(_refreshed.size()).is_equal(0)

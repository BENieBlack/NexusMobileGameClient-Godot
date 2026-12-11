## ReportGate（有効化の判別。client_design 8-1）の単体テスト。
## 6 入力 64 通りの全組合せを、式から独立に書いた真理値表で確かめる。
extends GdUnitTestSuite


## 設計 8-1 の式を、ReportGate とは別の書き方（場合分け）で書いた期待値。
## 戻り値: {dialog: bool, sender: ReportGate.SenderKind}
func _expected(inputs: ReportGate.Inputs) -> Dictionary:
	var is_qa := inputs.build_kind == "qa"
	var recording := inputs.record_state != ""
	var quiet_env := inputs.e2e_args or inputs.headless
	# 製品相当（qa でも debug でもない）は、何があっても出さない
	if not is_qa and not inputs.is_debug_build:
		return {"dialog": false, "sender": ReportGate.SenderKind.NONE}
	# e2e・ヘッドレスは、録画の指定が無ければ黙る
	if quiet_env and not recording:
		return {"dialog": false, "sender": ReportGate.SenderKind.NONE}
	# ここから先はダイアログを出す。録画の指定があれば偽の送信（webhook は要らない）
	if recording:
		return {"dialog": true, "sender": ReportGate.SenderKind.FAKE}
	if inputs.webhook_valid:
		return {"dialog": true, "sender": ReportGate.SenderKind.REAL}
	return {"dialog": true, "sender": ReportGate.SenderKind.NONE}


## 前提: build_kind・is_debug_build・webhook_valid・e2e_args・headless・record_state の
## 2 値ずつ = 64 通り。
## 操作: 全てを evaluate する。期待: ダイアログ・送信の種類・ボタンが真理値表と一致する。
## これが 64 通りの網羅で、①〜⑥の確かめる点（製品相当は常に無効・webhook と無関係にダイアログが決まる・
## webhook が偽なら REAL にならない・e2e/headless は録画なしで黙る・録画では webhook が偽でも FAKE）を含む。
func test_all_64_combinations() -> void:
	var count := 0
	for build_kind in ["", "qa"]:
		for is_debug in [false, true]:
			for webhook in [false, true]:
				for e2e in [false, true]:
					for headless in [false, true]:
						for record in ["", "ok"]:
							var inputs := ReportGate.Inputs.new(
								build_kind, is_debug, webhook, e2e, headless, record
							)
							var result := ReportGate.evaluate(inputs)
							var expected := _expected(inputs)
							var label := (
								"kind=%s debug=%s webhook=%s e2e=%s headless=%s record=%s"
								% [build_kind, is_debug, webhook, e2e, headless, record]
							)
							(
								assert_bool(result.dialog_enabled)
								. override_failure_message(label)
								. is_equal(expected["dialog"])
							)
							assert_int(result.sender_kind).override_failure_message(label).is_equal(
								expected["sender"]
							)
							(
								assert_bool(result.button_enabled)
								. override_failure_message(label)
								. is_equal(expected["sender"] != ReportGate.SenderKind.NONE)
							)
							count += 1
	assert_int(count).is_equal(64)


## 前提: null の入力。操作: evaluate。期待: 無効側（ダイアログなし・NONE・ボタンなし）。
func test_null_inputs_fall_to_disabled() -> void:
	var result := ReportGate.evaluate(null)
	assert_bool(result.dialog_enabled).is_false()
	assert_int(result.sender_kind).is_equal(ReportGate.SenderKind.NONE)
	assert_bool(result.button_enabled).is_false()


## 前提: 録画の状態が不正な値（定義外）。QA の複製で webhook も有効。
## 操作: evaluate。期待: 無効側に倒れる（不正な入力で偽の送信をつながない）。
func test_unknown_record_state_falls_to_disabled() -> void:
	var inputs := ReportGate.Inputs.new("qa", false, true, false, false, "bogus")
	var result := ReportGate.evaluate(inputs)
	assert_bool(result.dialog_enabled).is_false()
	assert_int(result.sender_kind).is_equal(ReportGate.SenderKind.NONE)


## 前提: 録画で許す状態の全値。操作: QA の複製・e2e で evaluate。期待: どれもダイアログが出て FAKE（8-3）。
func test_every_record_state_gives_fake_sender() -> void:
	for state in ReportGate.RECORD_STATES:
		var result := ReportGate.evaluate(
			ReportGate.Inputs.new("qa", false, false, true, true, state)
		)
		assert_bool(result.dialog_enabled).is_true()
		assert_int(result.sender_kind).is_equal(ReportGate.SenderKind.FAKE)
		assert_bool(result.button_enabled).is_true()


## 前提: 製品相当（build_kind が空・debug でない）。操作: 他の全入力を変えて evaluate。
## 期待: 常にダイアログなし・NONE（F1。製品の複製にはこのコードが無いが、入っても動かない）。
func test_product_like_build_is_always_off() -> void:
	for webhook in [false, true]:
		for e2e in [false, true]:
			for headless in [false, true]:
				for record in ["", "ok"]:
					var inputs := ReportGate.Inputs.new("", false, webhook, e2e, headless, record)
					var result := ReportGate.evaluate(inputs)
					assert_bool(result.dialog_enabled).is_false()
					assert_int(result.sender_kind).is_equal(ReportGate.SenderKind.NONE)


## 前提: 他の種類の build_kind（qa でも空でもない）で debug でもない。期待: 無効（qa だけが一次の判別）。
func test_other_build_kind_is_not_qa() -> void:
	var result := ReportGate.evaluate(ReportGate.Inputs.new("release", false, true))
	assert_bool(result.dialog_enabled).is_false()

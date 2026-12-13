## ErrorMessages の単体テスト（client_design.md 1-3 の表）: エラー種別ごとの表示文言と再試行の無効秒数。
##
## 種別ごとに文言が出し分けられること、メンテナンスはサーバーの title / message / end_at を使うこと、
## 429 だけ再試行ボタンを無効にする秒数が出ることを確かめる。
## 翻訳移行（client-localization client_design.md 6 節 PR3）: 日本語の文字列を直接比較するのをやめ、
## TranslationServer.translate(key) の戻り値（ja ロケール）と比較する。ロケールはテスト間で共有される
## エンジンの状態なので、before_test で ja に固定し、after_test で元に戻す（2-9 節。
## local_mst_item_repository_test.gd・settings_presenter_test.gd と同じ考え方）。
extends GdUnitTestSuite

var _saved_locale: String = ""


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	TranslationServer.set_locale(LocaleCode.DEFAULT)


func after_test() -> void:
	TranslationServer.set_locale(_saved_locale)


func _error(kind: AppError.Kind) -> AppError:
	return AppError.new(kind)


## 前提: 通信失敗（NETWORK）。期待: 電波を案内する文言。
func test_network_text() -> void:
	assert_str(ErrorMessages.text(_error(AppError.Kind.NETWORK))).is_equal(
		TranslationServer.translate("error.network")
	)


## 前提: メンテナンス（503）で title / message / end_at がある。期待: 3 つとも出る。
## 無ければ既定の文言（サーバーが本文を返さない場合でも空にならない）。
func test_maintenance_uses_server_fields_or_default() -> void:
	var error := _error(AppError.Kind.MAINTENANCE)
	error.maintenance = {"title": "定期メンテ", "message": "作業中です", "end_at": "2099-01-01 00:00:00"}
	var text := ErrorMessages.text(error)
	assert_str(text).contains("定期メンテ")
	assert_str(text).contains("作業中です")
	assert_str(text).contains("2099-01-01")

	var plain := _error(AppError.Kind.MAINTENANCE)
	assert_str(ErrorMessages.text(plain)).is_equal(
		TranslationServer.translate("error.maintenance_default")
	)


## 前提: end_at が null（終了未定）。期待: 「終了予定」の行を出さない。
func test_maintenance_without_end_at_omits_schedule() -> void:
	var error := _error(AppError.Kind.MAINTENANCE)
	error.maintenance = {"title": "メンテ", "message": "", "end_at": null}
	assert_str(ErrorMessages.text(error)).is_equal("メンテ")


## 前提: 429 で retry_after がある / ない。期待: 秒数入りの文（カウントダウンの最初の文と同じ）/ 秒数なしの文。
func test_rate_limited_text_with_and_without_retry_after() -> void:
	var limited := _error(AppError.Kind.RATE_LIMITED)
	limited.retry_after = 30
	assert_str(ErrorMessages.text(limited)).contains("あと約 30 秒後")
	assert_str(ErrorMessages.text(limited)).is_equal(ErrorMessages.rate_limited_countdown_text(30))
	assert_str(ErrorMessages.text(_error(AppError.Kind.RATE_LIMITED))).is_equal(
		TranslationServer.translate("error.rate_limited")
	)


## 前提: 残り秒数が 5・1・0・負数。期待: 正は「あと約 N 秒後に」、0 以下は「もう一度お試しください」の文。
func test_rate_limited_countdown_text() -> void:
	assert_str(ErrorMessages.rate_limited_countdown_text(5)).contains("あと約 5 秒後に")
	assert_str(ErrorMessages.rate_limited_countdown_text(1)).contains("あと約 1 秒後に")
	var done := TranslationServer.translate("error.rate_limited_done")
	assert_str(ErrorMessages.rate_limited_countdown_text(0)).is_equal(done)
	assert_str(ErrorMessages.rate_limited_countdown_text(-3)).is_equal(done)


## 前提: 429 で retry_after が 0。期待: 「しばらくしてから」の文（0 の「もう一度」の文は出ない）。
func test_rate_limited_zero_retry_after_text() -> void:
	var limited := _error(AppError.Kind.RATE_LIMITED)
	limited.retry_after = 0
	assert_str(ErrorMessages.text(limited)).contains("しばらくしてからお試しください")


## 前提: 業務エラー（299）。期待: コード入りの文言（message は補助表示）。
func test_business_text_has_code() -> void:
	var error := _error(AppError.Kind.BUSINESS)
	error.error_code = 20001
	error.message = "補助"
	var text := ErrorMessages.text(error)
	assert_str(text).contains("コード: 20001")
	assert_str(text).contains("補助")


## 前提: 業務エラー（299）で message がある。期待: 非本番（allow_insecure = true）は補助表示し、
## 本番（allow_insecure = false）は主文言のみで message を出さない（ADR 0011 (b)・2026-12-13 の決定）。
func test_business_text_message_only_shown_outside_production() -> void:
	var error := _error(AppError.Kind.BUSINESS)
	error.error_code = 20001
	error.message = "補助"
	assert_str(ErrorMessages.text(error, true)).contains("補助")
	var production_text := ErrorMessages.text(error, false)
	assert_str(production_text).contains("コード: 20001")
	assert_bool(production_text.contains("補助")).is_false()


## 前提: メンテナンスで title / message がある。期待: 非本番は両方出し、本番は title のみで message を出さない
## （title は主文言、message はサーバーの補助表示。ADR 0011 (b)・2026-12-13 の決定）。
func test_maintenance_message_only_shown_outside_production() -> void:
	var error := _error(AppError.Kind.MAINTENANCE)
	error.maintenance = {"title": "定期メンテ", "message": "作業中です"}
	var dev_text := ErrorMessages.text(error, true)
	assert_str(dev_text).contains("定期メンテ")
	assert_str(dev_text).contains("作業中です")

	var production_text := ErrorMessages.text(error, false)
	assert_str(production_text).contains("定期メンテ")
	assert_bool(production_text.contains("作業中です")).is_false()


## 前提: 409・503（SERVER_BUSY）・セッション失効・422・パース失敗。期待: それぞれ設計 1-3 の文言。
func test_other_kinds() -> void:
	assert_str(ErrorMessages.text(_error(AppError.Kind.CONFLICT))).contains("処理中です")
	assert_str(ErrorMessages.text(_error(AppError.Kind.SERVER_BUSY))).is_equal(
		TranslationServer.translate("error.server_busy")
	)
	assert_str(ErrorMessages.text(_error(AppError.Kind.SESSION_EXPIRED))).contains("最初からやり直します")
	assert_str(ErrorMessages.text(_error(AppError.Kind.VALIDATION))).contains("422")
	assert_str(ErrorMessages.text(_error(AppError.Kind.PARSE))).contains("読めませんでした")


## 前提: 署名不正（sign_up の 401）で、時刻ずれ（REQUEST_EXPIRED）とそれ以外。
## 期待: 時刻ずれだけ「端末の時刻」を案内する（利用者が直せるため別文言）。
func test_signature_text_distinguishes_clock_skew() -> void:
	var skew := _error(AppError.Kind.SIGNATURE)
	skew.error_name = "REQUEST_EXPIRED"
	assert_str(ErrorMessages.text(skew)).contains("端末の時刻")
	assert_str(ErrorMessages.text(_error(AppError.Kind.SIGNATURE))).contains("端末の確認に失敗")


## 前提: サーバーエラー（error_code あり / なし）。期待: あればコードを添える。
func test_server_error_text() -> void:
	var with_code := _error(AppError.Kind.SERVER_ERROR)
	with_code.error_code = 500
	assert_str(ErrorMessages.text(with_code)).contains("コード: 500")
	assert_str(ErrorMessages.text(_error(AppError.Kind.SERVER_ERROR))).is_equal(
		TranslationServer.translate("error.server_generic")
	)


## 前提: 429（retry_after = 7）とそれ以外。期待: 429 だけ 7 秒、他は 0（すぐ押せる）。
func test_retry_lock_seconds_only_for_rate_limited() -> void:
	var limited := _error(AppError.Kind.RATE_LIMITED)
	limited.retry_after = 7
	assert_int(ErrorMessages.retry_lock_seconds(limited)).is_equal(7)
	assert_int(ErrorMessages.retry_lock_seconds(_error(AppError.Kind.NETWORK))).is_equal(0)
	assert_int(ErrorMessages.retry_lock_seconds(null)).is_equal(0)

## GachaText（gacha client_design.md 1-5・4-4。純粋な関数）の単体テスト: 引けない理由の文・エラー文・再試行の可否・名前の代替。
extends GdUnitTestSuite

var _saved_locale: String = ""


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	TranslationServer.set_locale(LocaleCode.DEFAULT)


func after_test() -> void:
	TranslationServer.set_locale(_saved_locale)


func _error(code: int, kind: AppError.Kind = AppError.Kind.BUSINESS) -> AppError:
	var error := AppError.new(kind)
	error.error_code = code
	return error


func _option(reason: GachaBlockReason.Reason, cost_type: String = "diamond") -> GachaDrawOption:
	var option := GachaDrawOption.new()
	option.draw_count = 1
	option.cost_type = cost_type
	option.cost_amount = 150
	option.block_reason = reason
	return option


## 前提: 引けないボタンが複数（足りない・日次の上限）。期待: 優先順位の高い「日次の上限」の文を出す。
## 全部引ける・ボタンが無いときは空。
func test_shortage_text_prefers_daily_limit() -> void:
	var options: Array[GachaDrawOption] = [
		_option(GachaBlockReason.Reason.SHORT_OF_COST), _option(GachaBlockReason.Reason.DAILY_LIMIT)
	]
	assert_str(GachaText.shortage_text(options)).is_equal("本日の上限に達しています")
	var only_short: Array[GachaDrawOption] = [_option(GachaBlockReason.Reason.SHORT_OF_COST)]
	assert_str(GachaText.shortage_text(only_short)).is_equal("ダイヤが足りません")
	var ok: Array[GachaDrawOption] = [_option(GachaBlockReason.Reason.NONE)]
	assert_str(GachaText.shortage_text(ok)).is_empty()
	assert_str(GachaText.shortage_text([])).is_empty()


## 前提: ガチャ固有の error_code。期待: 専用の文で、BUSINESS の message は使わない。ガチャ固有でないものは再試行を出す。
func test_error_text_and_retry_by_error_code() -> void:
	var expected := {
		19001: "このガチャは利用できません",
		19003: "このガチャは開催期間外です",
		19004: "本日の上限に達しています",
		19005: "このガチャは現在引けません",
		19008: "候補を選んでください",
		1901: "アイテムが足りません",
		1902: "ダイヤが足りません",
	}
	for code: int in expected:
		var error := _error(code)
		error.message = "マスクされた文"
		assert_str(GachaText.error_text(error)).is_equal(expected[code])
		assert_bool(GachaText.can_retry(error)).is_false()
	assert_bool(GachaText.can_retry(_error(99999))).is_true()
	assert_bool(GachaText.can_retry(AppError.new(AppError.Kind.NETWORK))).is_true()
	assert_str(GachaText.error_text(_error(99999))).is_equal(ErrorMessages.text(_error(99999)))


## 前提: 名前の引けない景品。期待: 種別ごとの代替（「ユニット (ID:…)」「装備 (ID:…)」）。名前があればそれを出す。数量 0 は「×?」。
func test_content_name_fallback_and_amount() -> void:
	var view := GachaContentView.new()
	view.content_type = "unit"
	view.content_mst_id = "u1"
	assert_str(GachaText.content_name(view)).is_equal("ユニット (ID:u1)")
	view.content_type = "equipment"
	assert_str(GachaText.content_name(view)).is_equal("装備 (ID:u1)")
	view.name = "ポーション"
	assert_str(GachaText.content_name(view)).is_equal("ポーション")
	assert_str(GachaText.amount_text(0)).is_equal("×?")
	assert_str(GachaText.amount_text(3)).is_equal("×3")

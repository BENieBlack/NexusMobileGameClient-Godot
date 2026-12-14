## LoginBonusText の文字の組み立て（build_text・build_row_text。client_design.md 1-3 の文字の画面）のテスト。
## 画面を作らない純粋な静的関数の検査（presenter の画面のテストとはファイルを分ける）。
## 翻訳移行（client-localization client_design.md 6 節 PR6）: 日本語の文字列を直接比較するのをやめ、
## TranslationServer.translate(key) の戻り値（ja ロケール）と比較する。ロケールはテスト間で共有される
## エンジンの状態なので、before_test で ja に固定し、after_test で元に戻す（notification_text_test.gd と同じ考え方）。
extends GdUnitTestSuite

var _saved_locale: String = ""


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	TranslationServer.set_locale(LocaleCode.DEFAULT)


func after_test() -> void:
	TranslationServer.set_locale(_saved_locale)


func _displays(bonus: LoginBonus, name: String = "") -> LoginBonusDisplay:
	return LoginBonusDisplay.new(bonus, name)


## 前提: 無償ダイヤ（名前あり・名前なし）。期待: 名前があれば「名前 x数量」、無ければ固定名「無償ダイヤ x数量」。ID は出さない。
func test_text_free_diamond_name_rules() -> void:
	var bonus := LoginBonus.new("u", "item", "free_diamond", 100)
	assert_str(LoginBonusText.build_text([_displays(bonus, "確認用")])).contains("確認用 x100")
	var fixed := LoginBonusText.build_text([_displays(bonus)])
	assert_str(fixed).contains(
		TranslationServer.translate("login.bonus.free_diamond_fallback_name") + " x100"
	)
	assert_str(fixed).not_contains("ID:")


## 前提: 他の item と旧種別 diamond。期待: 名前が無ければ従来の「種別 (ID:…) x数量」、diamond は特別扱いせずそのまま。
func test_text_legacy_labels() -> void:
	var other := LoginBonus.new("u", "item", "other", 3)
	assert_str(LoginBonusText.build_text([_displays(other)])).contains(
		"%s (ID:other) x3" % TranslationServer.translate("login.bonus.resource_type_item")
	)
	var legacy := LoginBonus.new("u", "diamond", "diamond", 20)
	assert_str(LoginBonusText.build_text([_displays(legacy)])).contains("diamond (ID:diamond) x20")


## 前提: 報酬の行 1 件。期待: build_row_text は字下げなしの「名前 x数量」（行の部品が使う）。
func test_row_text_has_no_indent() -> void:
	var text := LoginBonusText.build_row_text(
		_displays(LoginBonus.new("u", "item", "coin", 5), "コイン")
	)
	assert_str(text).is_equal("コイン x5")


## 前提: リソースの種別（gold・stamina・unit・equipment・item）。期待: それぞれの翻訳キーの ja 訳。未知の種別はそのまま。
func test_resource_type_labels() -> void:
	var expected := {
		"gold": "login.bonus.resource_type_gold",
		"stamina": "login.bonus.resource_type_stamina",
		"unit": "login.bonus.resource_type_unit",
		"equipment": "login.bonus.resource_type_equipment",
		"item": "login.bonus.resource_type_item",
	}
	for type: String in expected:
		var bonus := LoginBonus.new("u", type, "x", 1)
		assert_str(LoginBonusText.build_text([_displays(bonus)])).contains(
			TranslationServer.translate(str(expected[type]))
		)


## 前提: grade を持つ受取。期待: 「名前 グレードN x数量」（翻訳キーの書式どおり）。
func test_grade_row_format() -> void:
	var bonus := LoginBonus.new("u", "unit", "7", 1, "", {"grade": 3})
	var text := LoginBonusText.build_row_text(_displays(bonus, "ユニットA"))
	assert_str(text).is_equal(
		TranslationServer.translate("login.bonus.grade_row") % ["ユニットA", 3, 1]
	)


## 前提: 受取なし。期待: 固定の受け取り済み文（fallback_received）。
func test_build_text_empty_shows_received_message() -> void:
	assert_str(LoginBonusText.build_text([])).is_equal(
		TranslationServer.translate("login.bonus.fallback_received")
	)


## 前提: 受取あり。期待: 1 行目は固定の見出し（fallback_header）。
func test_build_text_header() -> void:
	var displays: Array[LoginBonusDisplay] = [
		_displays(LoginBonus.new("u", "item", "coin", 5), "コイン")
	]
	var text := LoginBonusText.build_text(displays)
	assert_str(text.split("\n")[0]).is_equal(
		TranslationServer.translate("login.bonus.fallback_header")
	)


## 前提: 画面の固定文言（タイトル・再試行・タップの案内・取り直し後の Toast・受け取る・受け取り中）。
## 期待: それぞれの翻訳キーの ja 訳と一致する（.tscn 側は翻訳キーを text に置き、エンジンの自動翻訳に任せる。
## ここでは LoginBonusText 側の関数が正しいキーを引くことだけを確かめる）。
func test_static_screen_texts() -> void:
	assert_str(LoginBonusText.title()).is_equal(TranslationServer.translate("login.bonus.title"))
	assert_str(LoginBonusText.retry()).is_equal(TranslationServer.translate("login.bonus.retry"))
	assert_str(LoginBonusText.tap_hint()).is_equal(
		TranslationServer.translate("login.bonus.tap_hint")
	)
	assert_str(LoginBonusText.refreshed_toast()).is_equal(
		TranslationServer.translate("login.bonus.refreshed_toast")
	)
	assert_str(LoginBonusText.receive()).is_equal(
		TranslationServer.translate("login.bonus.receive")
	)
	assert_str(LoginBonusText.receiving()).is_equal(
		TranslationServer.translate("login.bonus.receiving")
	)


## 前提: presenter の静的な入口（build_text・build_row_text）。期待: LoginBonusText と同じ結果（既存の呼び出し元のための委譲）。
func test_presenter_entry_points_delegate() -> void:
	var displays: Array[LoginBonusDisplay] = [
		_displays(LoginBonus.new("u", "item", "coin", 5), "コイン")
	]
	assert_str(LoginBonusPresenter.build_text(displays)).is_equal(
		LoginBonusText.build_text(displays)
	)
	assert_str(LoginBonusPresenter.build_row_text(displays[0])).is_equal("コイン x5")

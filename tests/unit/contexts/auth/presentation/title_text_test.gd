## TitleText（タイトル画面の固定文言。client_design.md 0 節 j・6 節 PR9）の単体テスト。
## 画面を作らない純粋な静的関数の検査（presenter の画面のテストとはファイルを分ける。login_bonus_text_test.gd と同じ考え方）。
## 翻訳移行: 日本語の文字列を直接比較するのをやめ、TranslationServer.translate(key) の戻り値（ja ロケール）と
## 比較する。ロケールはテスト間で共有されるエンジンの状態なので、before_test で ja に固定し、
## after_test で元に戻す（notification_text_test.gd と同じ考え方）。
extends GdUnitTestSuite

var _saved_locale: String = ""


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	TranslationServer.set_locale(LocaleCode.DEFAULT)


func after_test() -> void:
	TranslationServer.set_locale(_saved_locale)


## 前提: 起動の進行に沿った固定文言（ロード中・確認中・サインアップ/サインイン・取得中・完了）。
## 期待: それぞれの翻訳キーの ja 訳と一致する（.tscn 側は翻訳キーを text に置き、エンジンの自動翻訳に任せる。
## ここでは TitleText 側の関数が正しいキーを引くことだけを確かめる）。
func test_stage_texts() -> void:
	assert_str(TitleText.loading()).is_equal(TranslationServer.translate("auth.title.loading"))
	assert_str(TitleText.retry()).is_equal(TranslationServer.translate("auth.title.retry"))
	assert_str(TitleText.checking_master()).is_equal(
		TranslationServer.translate("auth.title.checking_master")
	)
	assert_str(TitleText.master_toast_title()).is_equal(
		TranslationServer.translate("auth.title.master_toast_title")
	)
	assert_str(TitleText.signing_up()).is_equal(
		TranslationServer.translate("auth.title.signing_up")
	)
	assert_str(TitleText.signing_in()).is_equal(
		TranslationServer.translate("auth.title.signing_in")
	)
	assert_str(TitleText.fetching_game_data()).is_equal(
		TranslationServer.translate("auth.title.fetching_game_data")
	)
	assert_str(TitleText.login_success()).is_equal(
		TranslationServer.translate("auth.title.login_success")
	)


## 前提: マスターの更新の進捗 (3/10)。期待: 翻訳キーの書式どおり「マスターデータを更新中 (3/10)」。
func test_downloading_progress_formats_counts() -> void:
	assert_str(TitleText.downloading_progress(3, 10)).is_equal(
		TranslationServer.translate("auth.title.downloading_progress") % [3, 10]
	)


## 前提: マスター更新失敗の原因（FailureReason）の全パターン。
## 期待: label・toast がそれぞれ原因ごとの翻訳キー + continue_suffix（「保存済みのデータで続行します」）になる。
func test_master_failure_texts_per_reason() -> void:
	var cases := {
		CheckMasterDataResult.FailureReason.VERSION_UNAVAILABLE:
		"auth.title.master_failure_version_unavailable",
		CheckMasterDataResult.FailureReason.INVALID_DISTRIBUTION:
		"auth.title.master_failure_invalid_distribution",
		CheckMasterDataResult.FailureReason.DOWNLOAD_FAILED:
		"auth.title.master_failure_download_failed",
		CheckMasterDataResult.FailureReason.LOCAL_FAILED: "auth.title.master_failure_local_failed",
	}
	var suffix := TranslationServer.translate("auth.title.continue_suffix")
	for reason: int in cases:
		var key_prefix: String = cases[reason]
		assert_str(TitleText.master_failure_label(reason)).is_equal(
			TranslationServer.translate(key_prefix + "_label") + suffix
		)
		assert_str(TitleText.master_failure_toast(reason)).is_equal(
			TranslationServer.translate(key_prefix + "_toast") + suffix
		)


## 前提: 原因なし（NONE）・未知の値。期待: unknown のキーに落ちる（旧実装の `_` の分岐と同じ）。
func test_master_failure_texts_unknown_reason_falls_back() -> void:
	var suffix := TranslationServer.translate("auth.title.continue_suffix")
	for reason: int in [CheckMasterDataResult.FailureReason.NONE, 999]:
		assert_str(TitleText.master_failure_label(reason)).is_equal(
			TranslationServer.translate("auth.title.master_failure_unknown_label") + suffix
		)
		assert_str(TitleText.master_failure_toast(reason)).is_equal(
			TranslationServer.translate("auth.title.master_failure_unknown_toast") + suffix
		)

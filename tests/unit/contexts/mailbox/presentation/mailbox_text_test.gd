## MailboxText（メール画面の文言・日時・色・エラー文・再試行の可否。client_design.md 1-5・8-1）の単体テスト。
## 翻訳移行（client-localization client_design.md 6 節 PR4）: 日本語の文字列を直接比較するのをやめ、
## TranslationServer.translate(key) の戻り値（ja ロケール）と比較する。ロケールはテスト間で共有される
## エンジンの状態なので、before_test で ja に固定し、after_test で元に戻す（error_messages_test.gd・2-9 節と同じ考え方）。
extends GdUnitTestSuite

var _saved_locale: String = ""


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	TranslationServer.set_locale(LocaleCode.DEFAULT)


func after_test() -> void:
	TranslationServer.set_locale(_saved_locale)


func _business(code: int) -> AppError:
	var error := AppError.new(AppError.Kind.BUSINESS)
	error.error_code = code
	return error


## 前提: カテゴリ・優先度のキー。期待: サーバーの Category::label・Priority::label と同じ固定のラベル。未知・空は空文字。
func test_labels() -> void:
	assert_str(MailboxText.category_label("system")).is_equal(
		TranslationServer.translate("mailbox.category.system")
	)
	assert_str(MailboxText.category_label("battle")).is_equal(
		TranslationServer.translate("mailbox.category.battle")
	)
	assert_str(MailboxText.category_label("alliance")).is_equal(
		TranslationServer.translate("mailbox.category.alliance")
	)
	assert_str(MailboxText.category_label("friend")).is_equal(
		TranslationServer.translate("mailbox.category.friend")
	)
	assert_str(MailboxText.category_label("trade")).is_equal(
		TranslationServer.translate("mailbox.category.trade")
	)
	assert_str(MailboxText.category_label("reward")).is_equal(
		TranslationServer.translate("mailbox.category.reward")
	)
	assert_str(MailboxText.category_label("personal")).is_equal(
		TranslationServer.translate("mailbox.category.personal")
	)
	assert_str(MailboxText.category_label("")).is_empty()
	assert_str(MailboxText.priority_option_text("")).is_equal(MailboxText.priority_all())
	assert_str(MailboxText.priority_option_text("urgent")).is_equal(
		(
			TranslationServer.translate("mailbox.filter.priority_option")
			% TranslationServer.translate("mailbox.priority.urgent")
		)
	)
	assert_str(MailboxText.priority_option_text("important")).is_equal(
		(
			TranslationServer.translate("mailbox.filter.priority_option")
			% TranslationServer.translate("mailbox.priority.important")
		)
	)
	assert_str(MailboxText.priority_option_text("normal")).is_equal(
		(
			TranslationServer.translate("mailbox.filter.priority_option")
			% TranslationServer.translate("mailbox.priority.normal")
		)
	)
	assert_str(MailboxText.category_label("unknown")).is_empty()


## 前提: タブの未読数。期待: 1 以上だけ「（n）」を付ける。「未読 N」は 0 で空（非表示の判定）。
func test_tab_and_unread_text() -> void:
	assert_str(MailboxText.tab_text("報酬", 2)).is_equal(
		TranslationServer.translate("mailbox.list.tab_label") % ["報酬", 2]
	)
	assert_str(MailboxText.tab_text("報酬", 0)).is_equal("報酬")
	assert_str(MailboxText.unread_text(4)).is_equal(
		TranslationServer.translate("mailbox.list.unread_count") % 4
	)
	assert_str(MailboxText.unread_text(0)).is_empty()


## 前提: サーバーの日時（空白区切り・T 区切り・Z 付き）・空・形式違い。期待: 切り出して「MM/DD HH:mm」。読めないは空。
func test_format_datetime() -> void:
	assert_str(MailboxText.format_datetime("2026-12-04 18:30:00")).is_equal("12/04 18:30")
	assert_str(MailboxText.format_datetime("2026-01-03T09:05:00.000000Z")).is_equal("01/03 09:05")
	assert_str(MailboxText.format_datetime("")).is_empty()
	assert_str(MailboxText.format_datetime("12/04 18:30")).is_empty()
	assert_str(MailboxText.format_datetime("abc")).is_empty()


## 前提: 期限の文字列。期待: 空は「期限なし」、読めれば「期限 MM/DD HH:mm」、読めないは文字列をそのまま添える。
func test_expires_text() -> void:
	assert_str(MailboxText.expires_text("")).is_equal(MailboxText.no_expiry())
	assert_str(MailboxText.expires_text("2027-01-03 18:30:00")).is_equal(
		TranslationServer.translate("mailbox.common.expires_text") % "01/03 18:30"
	)
	assert_str(MailboxText.expires_text("そのうち")).is_equal(
		TranslationServer.translate("mailbox.common.expires_text") % "そのうち"
	)


## 前提: ラベルが一部空のメール。期待: 空の項目は区切りごと省く。送信者は sender_name、無ければ sender_type_label。
func test_meta_line_skips_empty_parts() -> void:
	var mail := MailItem.new()
	mail.category_label = "システム"
	mail.priority_label = "緊急"
	mail.sender_name = "システム運営"
	mail.created_at = "2026-12-04 18:30:00"
	assert_str(MailboxText.meta_line(mail)).is_equal("システム｜緊急｜システム運営｜12/04 18:30")
	mail.sender_name = ""
	mail.sender_type_label = "運営"
	assert_str(MailboxText.meta_line(mail)).is_equal("システム｜緊急｜運営｜12/04 18:30")
	mail.category_label = ""
	mail.priority_label = ""
	mail.sender_type_label = ""
	assert_str(MailboxText.meta_line(mail)).is_equal("12/04 18:30")
	mail.created_at = ""
	assert_str(MailboxText.meta_line(mail)).is_empty()


## 前提: 優先度の色の文字列。期待: #RRGGBB は読める。空・不正は灰（#6C757D）。
func test_priority_color() -> void:
	assert_bool(MailboxText.priority_color("#F44336").is_equal_approx(Color("#F44336"))).is_true()
	assert_bool(MailboxText.priority_color("").is_equal_approx(Color("#6C757D"))).is_true()
	assert_bool(MailboxText.priority_color("red?").is_equal_approx(Color("#6C757D"))).is_true()
	assert_bool(MailboxText.priority_color("#GGGGGG").is_equal_approx(Color("#6C757D"))).is_true()


## 前提: 添付の件数。期待: 最大件数を超えた分だけ「ほか N 件」。数量は桁区切り。
func test_more_and_amount_text() -> void:
	assert_str(MailboxText.more_text(2, 2)).is_empty()
	assert_str(MailboxText.more_text(5, 2)).is_equal(
		TranslationServer.translate("mailbox.list.more_count") % 3
	)
	assert_str(MailboxText.amount_text(5000)).is_equal("×5,000")
	assert_str(MailboxText.receive_all_count_text(6)).is_equal(
		TranslationServer.translate("mailbox.result.count_text") % 6
	)


## 前提: 一括受け取りの確認の対象と絞り込み。期待: すべて・カテゴリ名の文。注意文は優先度・未読・ロックのどれかが有効なときだけ。
func test_bulk_confirm_text() -> void:
	assert_str(MailboxText.bulk_confirm_text("")).is_equal(
		TranslationServer.translate("mailbox.confirm.bulk_text") % MailboxText.all_categories()
	)
	assert_str(MailboxText.bulk_confirm_text("reward")).is_equal(
		(
			TranslationServer.translate("mailbox.confirm.bulk_text")
			% (
				TranslationServer.translate("mailbox.confirm.category_target")
				% TranslationServer.translate("mailbox.category.reward")
			)
		)
	)
	assert_str(MailboxText.bulk_confirm_note(MailFilter.new("reward"))).is_empty()
	assert_str(MailboxText.bulk_confirm_note(MailFilter.new("", "urgent"))).is_equal(
		MailboxText.bulk_filter_note()
	)
	assert_str(MailboxText.bulk_confirm_note(MailFilter.new("", "", true))).is_not_empty()
	assert_str(MailboxText.bulk_confirm_note(MailFilter.new("", "", false, true))).is_not_empty()


## 前提: 同じ種別・ID が並ぶ添付（一括の結果）。期待: 数量を合算して最初に出た順に並ぶ。元の値は書き換えない。
func test_merge_views_sums_by_type_and_id() -> void:
	var a := MailContentView.new("ゴールド", "item", "gold", "", 5000, "gold", "gold")
	var b := MailContentView.new("ダイヤ", "item", "free_diamond", "", 100, "item", "free_diamond")
	var c := MailContentView.new("ゴールド", "item", "gold", "", 300, "gold", "gold")
	var views: Array[MailContentView] = [a, b, c]
	var merged := MailboxText.merge_views(views)
	assert_int(merged.size()).is_equal(2)
	assert_str(merged[0].name).is_equal("ゴールド")
	assert_int(merged[0].amount).is_equal(5300)
	assert_int(merged[1].amount).is_equal(100)
	assert_int(a.amount).is_equal(5000)


## 前提: メール固有のエラーコード。期待: 5 つは専用の文。receive_all の 20001 だけ別文。20003 など他は ErrorMessages。
func test_error_text_by_code() -> void:
	var op := MailboxText.Op.RECEIVE
	assert_str(MailboxText.error_text(_business(20001), op)).is_equal(
		TranslationServer.translate("mailbox.error.not_found")
	)
	assert_str(MailboxText.error_text(_business(20001), MailboxText.Op.RECEIVE_ALL)).is_equal(
		MailboxText.nothing_to_receive()
	)
	assert_str(MailboxText.error_text(_business(20002), op)).is_equal(
		TranslationServer.translate("mailbox.error.already_received")
	)
	assert_str(MailboxText.error_text(_business(20004), MailboxText.Op.LOCK)).is_equal(
		TranslationServer.translate("mailbox.error.already_deleted")
	)
	assert_str(MailboxText.error_text(_business(20005), op)).is_equal(
		TranslationServer.translate("mailbox.error.expired")
	)
	assert_str(MailboxText.error_text(_business(99999), op)).is_equal(
		TranslationServer.translate("mailbox.error.internal")
	)
	# それ以外は ErrorMessages に任せる
	assert_str(MailboxText.error_text(_business(20003), op)).is_equal(
		ErrorMessages.text(_business(20003))
	)
	var network := AppError.new(AppError.Kind.NETWORK)
	assert_str(MailboxText.error_text(network, op)).is_equal(ErrorMessages.text(network))
	# 99999 は HTTP が 500 系（SERVER_ERROR）でも同じ文（Kind を問わず error_code で分類する）
	var server := AppError.new(AppError.Kind.SERVER_ERROR)
	server.error_code = 99999
	assert_str(MailboxText.error_text(server, op)).is_equal(
		TranslationServer.translate("mailbox.error.internal")
	)


## 前提: エラー。期待: メール固有の 4 つ（20001・20002・20004・20005）は再試行なし。99999・通信断・それ以外の BUSINESS は再試行あり。
func test_can_retry() -> void:
	for code in [20001, 20002, 20004, 20005]:
		assert_bool(MailboxText.can_retry(_business(code))).is_false()
	assert_bool(MailboxText.can_retry(_business(99999))).is_true()
	assert_bool(MailboxText.can_retry(_business(20003))).is_true()
	for kind in [
		AppError.Kind.NETWORK,
		AppError.Kind.CONFLICT,
		AppError.Kind.MAINTENANCE,
		AppError.Kind.SERVER_BUSY,
		AppError.Kind.RATE_LIMITED,
		AppError.Kind.SERVER_ERROR,
	]:
		assert_bool(MailboxText.can_retry(AppError.new(kind))).is_true()


## 前提: ラベルとボタン。期待: show_error が文を出し、メール固有の 4 つは再試行を隠し、通信断は出す。セッション切れは隠す。
func test_show_error_controls_retry_button() -> void:
	var label: Label = auto_free(Label.new())
	var retry: Button = auto_free(Button.new())
	MailboxText.show_error(label, retry, _business(20002), MailboxText.Op.RECEIVE)
	assert_str(label.text).is_equal(TranslationServer.translate("mailbox.error.already_received"))
	assert_bool(retry.visible).is_false()
	MailboxText.show_error(label, retry, AppError.new(AppError.Kind.NETWORK), MailboxText.Op.LIST)
	assert_str(label.text).is_equal(TranslationServer.translate("error.network"))
	assert_bool(retry.visible).is_true()
	MailboxText.show_error(label, retry, _business(99999), MailboxText.Op.RECEIVE)
	assert_bool(retry.visible).is_true()
	MailboxText.show_error(
		label, retry, AppError.new(AppError.Kind.SESSION_EXPIRED), MailboxText.Op.LIST
	)
	assert_bool(retry.visible).is_false()


## 前提: 受け手あり。期待: 専用文の枝（20002）は announce で app_error_shown を 1 回出し、ErrorView の枝（通信断）も 1 回。
## セッション切れの枝は出さない（対象外）。文言は変わらない。
func test_show_error_announces_in_dedicated_branch() -> void:
	var shown: Array = []
	var receiver := func(error: AppError, anchor: Node) -> void: shown.append([error, anchor])
	EventBus.app_error_shown.connect(receiver)
	var label: Label = auto_free(Label.new())
	var retry: Button = auto_free(Button.new())
	var dedicated := _business(20002)
	MailboxText.show_error(label, retry, dedicated, MailboxText.Op.RECEIVE)
	var after_dedicated := shown.duplicate()
	var dedicated_text := label.text
	MailboxText.show_error(label, retry, AppError.new(AppError.Kind.NETWORK), MailboxText.Op.LIST)
	var after_network := shown.size()
	MailboxText.show_error(
		label, retry, AppError.new(AppError.Kind.SESSION_EXPIRED), MailboxText.Op.LIST
	)
	# assert が落ちても接続が残らないよう、先に外してから確かめる
	EventBus.app_error_shown.disconnect(receiver)
	assert_int(after_dedicated.size()).is_equal(1)
	assert_object(after_dedicated[0][0]).is_same(dedicated)
	assert_object(after_dedicated[0][1]).is_same(label)
	assert_str(dedicated_text).is_equal(
		TranslationServer.translate("mailbox.error.already_received")
	)
	assert_int(after_network).is_equal(2)
	assert_int(shown.size()).is_equal(2)


## 前提: 429 のカウントダウン中に、専用文の枝（20002・99999・SESSION_EXPIRED）で show_error する。
## 期待: 直前のカウントダウンが止まり、専用文が上書きされない。
func test_show_error_dedicated_branch_stops_countdown() -> void:
	var limited := AppError.new(AppError.Kind.RATE_LIMITED)
	limited.retry_after = 1
	var cases := [
		[_business(20002), TranslationServer.translate("mailbox.error.already_received")],
		[_business(99999), TranslationServer.translate("mailbox.error.internal")],
		[
			AppError.new(AppError.Kind.SESSION_EXPIRED),
			TranslationServer.translate("error.session_expired")
		],
	]
	for item in cases:
		var label: Label = auto_free(Label.new())
		var retry: Button = auto_free(Button.new())
		add_child(label)
		add_child(retry)
		MailboxText.show_error(label, retry, limited, MailboxText.Op.LIST)
		MailboxText.show_error(label, retry, item[0], MailboxText.Op.RECEIVE)
		# 1 秒の刻みを越えて待つ。止まっていなければ「もう一度」の文に書き換わる
		await await_millis(1300)
		assert_str(label.text).is_equal(item[1])
		# セッション切れの枝は再試行ボタンを隠すだけ（無効のまま。見えないので害はない）
		assert_bool(retry.disabled).is_equal(item[0].kind == AppError.Kind.SESSION_EXPIRED)

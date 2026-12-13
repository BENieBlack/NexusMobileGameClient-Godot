## メール画面の文言・日時の整形・色・エラー文・再試行の可否（client_design.md 1-5・5-6。純粋な関数）。
##
## 目的: 画面（presenter・各部品）が固定文字を持たず、ここから引く。単体テストで文言を確かめる。
## 分類と文言の分担: エラーの分類（20001〜20005・99999）は domain の MailboxError、文言はここ。
##   メール固有の 5 つ以外は ErrorMessages.text に任せる。サーバーの message には頼らない（本番ではマスクされる）。
## 注意: タブ・優先度の選択肢の文字は、サーバーの Category::label・Priority::label と同じ文字の固定値
##   （二重管理。MB-P6）。0 件のカテゴリもタブに出すため。
## 翻訳: client-localization（docs/design/client-localization/client_design.md 6 節 PR4）で tr() に移行した。
##       `*_text.gd` は `static func` だけで Node のインスタンスを持たないので、`tr()`（`Object.tr()`）ではなく
##       `TranslationServer.translate(key)` を使う（settings_text.gd・error_messages.gd と同じ理由）。
##       `%d`・`%s` の差し込みは、引数が 1 つだけなので `%` 演算子をそのまま使う（5-1 節の既定案）。
class_name MailboxText
extends RefCounted

## エラーを出した操作（20001 の文が receive_all だけ違う）
enum Op { LIST, OPEN, RECEIVE, RECEIVE_ALL, LOCK }

## 優先度の色が読めないとき（応答の priority_color が空・不正）の灰
const FALLBACK_PRIORITY_COLOR := Color("#6C757D")
## 一覧の行・タブ・ヘッダーの暗い紺（ホームなどの暗い紺のパネルに合わせる。client_design.md 1-3）
const PANEL_BG := Color(0.07, 0.11, 0.2, 0.92)
const PANEL_BORDER := Color(0.45, 0.6, 0.85, 0.7)
const PANEL_SELECTED_BG := Color(0.2, 0.4, 0.7, 0.95)

## カテゴリ・優先度のコード → 翻訳キー（値そのものは持たず、CSV（assets/i18n/text.csv）から引く）
const _CATEGORY_KEYS := {
	"system": "mailbox.category.system",
	"battle": "mailbox.category.battle",
	"alliance": "mailbox.category.alliance",
	"friend": "mailbox.category.friend",
	"trade": "mailbox.category.trade",
	"reward": "mailbox.category.reward",
	"personal": "mailbox.category.personal",
}
const _PRIORITY_KEYS := {
	"urgent": "mailbox.priority.urgent",
	"important": "mailbox.priority.important",
	"normal": "mailbox.priority.normal",
}
## メール固有のエラー文のキー（error_text が分類ごとに引く）
const _ERROR_KEYS := {
	"not_found": "mailbox.error.not_found",
	"already_received": "mailbox.error.already_received",
	"already_deleted": "mailbox.error.already_deleted",
	"expired": "mailbox.error.expired",
	"internal": "mailbox.error.internal",
}
const _META_SEPARATOR := "｜"


static func back() -> String:
	return TranslationServer.translate("mailbox.common.back")


static func title() -> String:
	return TranslationServer.translate("mailbox.list.title")


static func refreshing() -> String:
	return TranslationServer.translate("mailbox.list.refreshing")


static func loading() -> String:
	return TranslationServer.translate("mailbox.list.loading")


static func tab_all() -> String:
	return TranslationServer.translate("mailbox.list.tab_all")


static func priority_all() -> String:
	return TranslationServer.translate("mailbox.filter.priority_all")


static func unread_only() -> String:
	return TranslationServer.translate("mailbox.filter.unread_only")


static func locked_only() -> String:
	return TranslationServer.translate("mailbox.filter.locked_only")


static func clear_filter() -> String:
	return TranslationServer.translate("mailbox.filter.clear")


static func empty() -> String:
	return TranslationServer.translate("mailbox.list.empty")


static func empty_filtered() -> String:
	return TranslationServer.translate("mailbox.list.empty_filtered")


static func lock_label() -> String:
	return TranslationServer.translate("mailbox.list.lock_label")


static func no_content() -> String:
	return TranslationServer.translate("mailbox.common.no_content")


static func received() -> String:
	return TranslationServer.translate("mailbox.list.received")


static func no_expiry() -> String:
	return TranslationServer.translate("mailbox.common.no_expiry")


static func attachment() -> String:
	return TranslationServer.translate("mailbox.detail.attachment")


static func receive() -> String:
	return TranslationServer.translate("mailbox.detail.receive_button")


static func receiving() -> String:
	return TranslationServer.translate("mailbox.common.receiving")


static func already_received_notice() -> String:
	return TranslationServer.translate("mailbox.detail.already_received_notice")


static func no_content_notice() -> String:
	return TranslationServer.translate("mailbox.detail.no_content_notice")


static func unreceivable_notice() -> String:
	return TranslationServer.translate("mailbox.detail.unreceivable_notice")


static func lock_action() -> String:
	return TranslationServer.translate("mailbox.detail.lock_action")


static func unlock_action() -> String:
	return TranslationServer.translate("mailbox.detail.unlock_action")


static func processing() -> String:
	return TranslationServer.translate("mailbox.detail.processing")


static func close() -> String:
	return TranslationServer.translate("mailbox.common.close")


static func retry() -> String:
	return TranslationServer.translate("mailbox.common.retry")


static func result_heading() -> String:
	return TranslationServer.translate("mailbox.result.heading")


static func receive_all_button() -> String:
	return TranslationServer.translate("mailbox.list.receive_all_button")


static func all_categories() -> String:
	return TranslationServer.translate("mailbox.confirm.all_categories")


static func bulk_filter_note() -> String:
	return TranslationServer.translate("mailbox.confirm.bulk_filter_note")


static func cancel() -> String:
	return TranslationServer.translate("mailbox.confirm.cancel")


static func open_failed() -> String:
	return TranslationServer.translate("mailbox.detail.open_failed")


static func nothing_to_receive() -> String:
	return TranslationServer.translate("mailbox.confirm.nothing_to_receive")


## カテゴリのラベル（空・未知は空文字）。
static func category_label(category: String) -> String:
	if not _CATEGORY_KEYS.has(category):
		return ""
	return TranslationServer.translate(str(_CATEGORY_KEYS[category]))


## 優先度のラベル（空・未知は空文字）。
static func priority_label(priority: String) -> String:
	if not _PRIORITY_KEYS.has(priority):
		return ""
	return TranslationServer.translate(str(_PRIORITY_KEYS[priority]))


## 優先度の選択肢の文字（OptionButton）。priority は空ならすべて。
static func priority_option_text(priority: String) -> String:
	if priority == "":
		return priority_all()
	return TranslationServer.translate("mailbox.filter.priority_option") % priority_label(priority)


## タブの文字「<ラベル>（<未読数>）」。未読数 0 以下は数を付けない。
static func tab_text(label: String, unread: int) -> String:
	if unread <= 0:
		return label
	return TranslationServer.translate("mailbox.list.tab_label") % [label, unread]


## ヘッダー右の「未読 N」。0 以下は空（非表示にする側の判定にも使う）。
static func unread_text(total_unread: int) -> String:
	if total_unread <= 0:
		return ""
	return TranslationServer.translate("mailbox.list.unread_count") % total_unread


## サーバーの日時の文字列（"2026-12-04 18:30:00"・"2026-12-04T18:30:00Z" など）を「MM/DD HH:mm」にする。
## 文字列を切り出すだけで時差の変換はしない（MB-P11）。読めない・空は空文字。
static func format_datetime(text: String) -> String:
	var regex := RegEx.create_from_string("^\\d{4}-(\\d{2})-(\\d{2})[T ](\\d{2}):(\\d{2})")
	var matched := regex.search(text)
	if matched == null:
		return ""
	return (
		"%s/%s %s:%s"
		% [
			matched.get_string(1),
			matched.get_string(2),
			matched.get_string(3),
			matched.get_string(4)
		]
	)


## 期限の文字。受け取り済みの表示は呼び出し側。空は「期限なし」、読めない文字列はそのまま添える。
static func expires_text(expires_at: String) -> String:
	if expires_at == "":
		return no_expiry()
	var formatted := format_datetime(expires_at)
	return (
		TranslationServer.translate("mailbox.common.expires_text")
		% (formatted if formatted != "" else expires_at)
	)


## 一覧の 2 行目・詳細の 2 行目「カテゴリ｜優先度｜送信者｜作成日時」。null・空の項目は区切りごと省く。
static func meta_line(mail: MailItem) -> String:
	var sender := mail.sender_name if mail.sender_name != "" else mail.sender_type_label
	var parts: Array[String] = []
	for part in [
		mail.category_label, mail.priority_label, sender, format_datetime(mail.created_at)
	]:
		if str(part) != "":
			parts.append(str(part))
	return _META_SEPARATOR.join(parts)


## 優先度の色（"#RRGGBB"）。空・読めないときは灰。
static func priority_color(hex: String) -> Color:
	if hex == "" or not Color.html_is_valid(hex):
		return FALLBACK_PRIORITY_COLOR
	return Color.html(hex)


## 一覧の添付の「ほか N 件」（max_shown 件を超えた分）。超えなければ空。
static func more_text(total: int, max_shown: int) -> String:
	if total <= max_shown:
		return ""
	return TranslationServer.translate("mailbox.list.more_count") % (total - max_shown)


## 「×数量」（桁区切り）。
static func amount_text(amount: int) -> String:
	return "×" + NumberText.format_number(amount)


## 一括結果の見出しの下の文「N 件のメールを受け取りました」。
static func receive_all_count_text(total_count: int) -> String:
	return TranslationServer.translate("mailbox.result.count_text") % total_count


## 一括受け取りの確認の本文。category が空なら「すべてのカテゴリ」、あれば「カテゴリ「報酬」」。
static func bulk_confirm_text(category: String) -> String:
	var target := all_categories()
	if category != "":
		target = (
			TranslationServer.translate("mailbox.confirm.category_target")
			% category_label(category)
		)
	# 「、」の後ろで改行する（幅 936 で「まとめ／て」と中途半端に折り返されるのを避ける）
	return TranslationServer.translate("mailbox.confirm.bulk_text") % target


## 一括の確認の注意文。優先度・未読のみ・ロック中のみのどれかが有効なときだけ（なければ空）。
static func bulk_confirm_note(filter: MailFilter) -> String:
	return bulk_filter_note() if filter.has_non_category_condition() else ""


## 同じ種別・ID の添付の数量を合算する（一括の結果の表示だけ。順序は最初に出た順。MB-P4）。
static func merge_views(views: Array[MailContentView]) -> Array[MailContentView]:
	var merged: Array[MailContentView] = []
	var index_of := {}
	for view in views:
		var key := "%s|%s" % [view.type, view.id]
		if index_of.has(key):
			var target: MailContentView = merged[index_of[key]]
			target.amount += view.amount
			continue
		index_of[key] = merged.size()
		merged.append(
			MailContentView.new(
				view.name,
				view.icon_type,
				view.icon_id,
				view.item_type,
				view.amount,
				view.type,
				view.id
			)
		)
	return merged


## エラー文。メール固有の 5 つ（error_code で分類）は専用の文、それ以外は ErrorMessages.text。
static func error_text(error: AppError, op: Op) -> String:
	match MailboxError.classify(error):
		MailboxError.Type.NOT_FOUND:
			return (
				nothing_to_receive()
				if op == Op.RECEIVE_ALL
				else TranslationServer.translate(str(_ERROR_KEYS["not_found"]))
			)
		MailboxError.Type.ALREADY_RECEIVED:
			return TranslationServer.translate(str(_ERROR_KEYS["already_received"]))
		MailboxError.Type.ALREADY_DELETED:
			return TranslationServer.translate(str(_ERROR_KEYS["already_deleted"]))
		MailboxError.Type.EXPIRED:
			return TranslationServer.translate(str(_ERROR_KEYS["expired"]))
		MailboxError.Type.INTERNAL:
			return TranslationServer.translate(str(_ERROR_KEYS["internal"]))
	return ErrorMessages.text(error)


## 再試行を出すか。メール固有の 4 つ（再試行しても同じ結果）は出さない。それ以外は出す。
static func can_retry(error: AppError) -> bool:
	return not MailboxError.is_final(error)


## エラーを label に出し、再試行ボタンの表示を決める（一覧・詳細・確認で共通）。
## メール固有の 5 つは専用の文（4 つは再試行なし・99999 は再試行あり）。それ以外は ErrorView（429 の待ちつき）。
## 専用文の枝は ErrorView を通らず label を直接書くので、先に invalidate して直前の 429 のカウントダウンを止める。
static func show_error(label: Label, retry_button: Button, error: AppError, op: Op) -> void:
	# セッション切れは文だけ（2 秒後にタイトルへ戻るので再試行は出さない）
	if error != null and error.kind == AppError.Kind.SESSION_EXPIRED:
		ErrorView.invalidate(retry_button)
		label.text = ErrorMessages.text(error)
		retry_button.visible = false
		return
	if MailboxError.classify(error) == MailboxError.Type.OTHER:
		ErrorView.show_error(label, retry_button, error)
		return
	ErrorView.invalidate(retry_button)
	label.text = error_text(error, op)
	retry_button.visible = can_retry(error)
	retry_button.disabled = false
	# 専用文の枝は ErrorView.show_error を通らないので、出したことだけ伝える（文言は変えない）
	ErrorView.announce(error, label)


## 暗い紺のパネルの見た目（行・ヘッダー・タブ）。bg の不透明度は呼び出し側が決める。
static func panel_style(bg: Color = PANEL_BG, radius: int = 24) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.set_corner_radius_all(radius)
	style.set_border_width_all(3)
	style.border_color = PANEL_BORDER
	style.content_margin_left = 20.0
	style.content_margin_right = 20.0
	style.content_margin_top = 12.0
	style.content_margin_bottom = 12.0
	return style


## トグルボタン（タブ・未読のみ・ロック中のみ）を暗い紺の見た目にする。オンは明るい青。
static func style_toggle(button: Button) -> void:
	var normal := panel_style(PANEL_BG, 20)
	var selected := panel_style(PANEL_SELECTED_BG, 20)
	var disabled := panel_style(Color(PANEL_BG, 0.5), 20)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", normal)
	button.add_theme_stylebox_override("pressed", selected)
	button.add_theme_stylebox_override("hover_pressed", selected)
	button.add_theme_stylebox_override("disabled", disabled)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

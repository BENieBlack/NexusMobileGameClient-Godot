## メール画面の文言・日時の整形・色・エラー文・再試行の可否（client_design.md 1-5・5-6。純粋な関数）。
##
## 目的: 画面（presenter・各部品）が固定文字を持たず、ここから引く。単体テストで文言を確かめる。
## 分類と文言の分担: エラーの分類（20001〜20005・99999）は domain の MailboxError、文言はここ。
##   メール固有の 5 つ以外は ErrorMessages.text に任せる。サーバーの message には頼らない（本番ではマスクされる）。
## 注意: タブ・優先度の選択肢の文字は、サーバーの Category::label・Priority::label と同じ文字の固定値
##   （二重管理。MB-P6）。0 件のカテゴリもタブに出すため。
class_name MailboxText
extends RefCounted

## エラーを出した操作（20001 の文が receive_all だけ違う）
enum Op { LIST, OPEN, RECEIVE, RECEIVE_ALL, LOCK }

const BACK := "戻る"
const TITLE := "メール"
const REFRESHING := "更新中…"
const LOADING := "読み込み中…"
const TAB_ALL := "すべて"
const PRIORITY_ALL := "優先度：すべて"
const UNREAD_ONLY := "未読のみ"
const LOCKED_ONLY := "ロック中のみ"
const CLEAR_FILTER := "絞り込みを解除"
const EMPTY := "メールがありません"
const EMPTY_FILTERED := "条件に合うメールがありません"
const LOCK_LABEL := "ロック"
const NO_CONTENT := "添付なし"
const RECEIVED := "受け取り済み"
const NO_EXPIRY := "期限なし"
const ATTACHMENT := "添付"
const RECEIVE := "受け取る"
const RECEIVING := "受け取り中…"
const ALREADY_RECEIVED_NOTICE := "受け取り済みです"
const NO_CONTENT_NOTICE := "添付はありません"
const UNRECEIVABLE_NOTICE := "このメールの添付はアプリでは受け取れません"
const LOCK_ACTION := "ロックする"
const UNLOCK_ACTION := "ロックを解除"
const PROCESSING := "処理中…"
const CLOSE := "閉じる"
const RETRY := "再試行"
const RESULT_HEADING := "受け取りました"
const RECEIVE_ALL_BUTTON := "一括受け取り"
const ALL_CATEGORIES := "すべてのカテゴリ"
const BULK_FILTER_NOTE := "優先度・未読・ロックの絞り込みは一括受け取りには反映されません。"
const CANCEL := "やめる"
const OPEN_FAILED := "既読を記録できませんでした"
const NOTHING_TO_RECEIVE := "受け取るものがありません"

## 優先度の色が読めないとき（応答の priority_color が空・不正）の灰
const FALLBACK_PRIORITY_COLOR := Color("#6C757D")
## 一覧の行・タブ・ヘッダーの暗い紺（ホームなどの暗い紺のパネルに合わせる。client_design.md 1-3）
const PANEL_BG := Color(0.07, 0.11, 0.2, 0.92)
const PANEL_BORDER := Color(0.45, 0.6, 0.85, 0.7)
const PANEL_SELECTED_BG := Color(0.2, 0.4, 0.7, 0.95)

const _CATEGORY_LABELS := {
	"system": "システム",
	"battle": "戦闘レポート",
	"alliance": "アライアンス",
	"friend": "フレンド",
	"trade": "取引",
	"reward": "報酬",
	"personal": "個人",
}
const _PRIORITY_LABELS := {"urgent": "緊急", "important": "重要", "normal": "通常"}
const _META_SEPARATOR := "｜"


## カテゴリのラベル（空・未知は空文字）。
static func category_label(category: String) -> String:
	return str(_CATEGORY_LABELS.get(category, ""))


## 優先度のラベル（空・未知は空文字）。
static func priority_label(priority: String) -> String:
	return str(_PRIORITY_LABELS.get(priority, ""))


## 優先度の選択肢の文字（OptionButton）。priority は空ならすべて。
static func priority_option_text(priority: String) -> String:
	if priority == "":
		return PRIORITY_ALL
	return "優先度：" + priority_label(priority)


## タブの文字「<ラベル>（<未読数>）」。未読数 0 以下は数を付けない。
static func tab_text(label: String, unread: int) -> String:
	if unread <= 0:
		return label
	return "%s（%d）" % [label, unread]


## ヘッダー右の「未読 N」。0 以下は空（非表示にする側の判定にも使う）。
static func unread_text(total_unread: int) -> String:
	if total_unread <= 0:
		return ""
	return "未読 %d" % total_unread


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
		return NO_EXPIRY
	var formatted := format_datetime(expires_at)
	return "期限 " + (formatted if formatted != "" else expires_at)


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
	return "ほか %d 件" % (total - max_shown)


## 「×数量」（桁区切り）。
static func amount_text(amount: int) -> String:
	return "×" + NumberText.format_number(amount)


## 一括結果の見出しの下の文「N 件のメールを受け取りました」。
static func receive_all_count_text(total_count: int) -> String:
	return "%d 件のメールを受け取りました" % total_count


## 一括受け取りの確認の本文。category が空なら「すべてのカテゴリ」、あれば「カテゴリ「報酬」」。
static func bulk_confirm_text(category: String) -> String:
	var target := ALL_CATEGORIES
	if category != "":
		target = "カテゴリ「%s」" % category_label(category)
	# 「、」の後ろで改行する（幅 936 で「まとめ／て」と中途半端に折り返されるのを避ける）
	return "%sの未受け取りのメールを、\nまとめて受け取ります。" % target


## 一括の確認の注意文。優先度・未読のみ・ロック中のみのどれかが有効なときだけ（なければ空）。
static func bulk_confirm_note(filter: MailFilter) -> String:
	return BULK_FILTER_NOTE if filter.has_non_category_condition() else ""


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
			return NOTHING_TO_RECEIVE if op == Op.RECEIVE_ALL else "メールが見つかりません"
		MailboxError.Type.ALREADY_RECEIVED:
			return "すでに受け取り済みです"
		MailboxError.Type.ALREADY_DELETED:
			return "このメールは削除されています"
		MailboxError.Type.EXPIRED:
			return "期限が切れています"
		MailboxError.Type.INTERNAL:
			return "受け取れませんでした。しばらくしてからお試しください"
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

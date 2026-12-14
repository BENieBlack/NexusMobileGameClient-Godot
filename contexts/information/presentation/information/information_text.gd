## お知らせ画面の文言・カテゴリのラベルと色・日付の整形・タブの並び・パネルの見た目（client_design.md 1-3・1-5。純粋な関数）。
##
## 目的: 画面（presenter・行・本文）が固定文字・色を持たず、ここから引く。単体テストで文言を確かめる。
## 分担: エラーの文は ErrorMessages.text に任せる（お知らせ固有のエラーコードは無い。4-2）。
## 注意:
##   - カテゴリのラベルはクライアントが固定で持つ（応答にはコードだけでラベルは載らない。IN-P7）。
##     コードの値はサーバーの定義（api.md 3 節）の important・event・maintenance・bug（gacha は廃止。人の指示）。
##   - パネルの色・角丸は、メールの MailboxText と同じ値を持ち直している（他コンテキストの presentation は
##     参照できない。P2・IN-P11）。見た目を変えるときは両方を直す。
## 翻訳: client-localization（docs/design/client-localization/client_design.md 6 節 PR8）で tr() に移行した。
##   `*_text.gd` は `static func` だけで Node のインスタンスを持たないので、`tr()`（`Object.tr()`）ではなく
##   `TranslationServer.translate(key)` を使う（notification_text.gd・mailbox_text.gd と同じ理由）。
##   CONTENT_UNREADABLE だけ先に PR3（0 節 m）で移行済み（規約の CONTENT_UNREADABLE_MESSAGE と同じ考え方の文言のため）。
class_name InformationText
extends RefCounted

## 画面を開いたときに選んでいるタブ（先頭の「重要」。「すべて」のタブは無く、常にどれか 1 つが選ばれている）
const DEFAULT_TAB := "important"
## 未読の印（言語に依存しない記号なので翻訳しない。notification_text.gd と同じ）
const UNREAD_MARK := "●"

## タブに出す順（サーバーの 4 カテゴリ。1-5）。未知のカテゴリ（廃止した gacha を含む）のお知らせはどのタブにも出ない
const TAB_CODES: Array[String] = ["important", "event", "maintenance", "bug"]
## 未知・空のカテゴリの帯の色（灰）
const UNKNOWN_CATEGORY_COLOR := Color("#6C757D")
## 未読の「●」の色（メールと同じ水色）
const UNREAD_DOT_COLOR := Color(0.55, 0.85, 1.0, 1)
## 暗い紺のパネル（ホーム・メールに合わせる）
const PANEL_BG := Color(0.07, 0.11, 0.2, 0.92)
const PANEL_BORDER := Color(0.45, 0.6, 0.85, 0.7)
const PANEL_SELECTED_BG := Color(0.2, 0.4, 0.7, 0.95)

## カテゴリのコード → 翻訳キー（値そのものは持たず、CSV〔assets/i18n/text.csv〕から引く。notification_text.gd の
## _GROUP_KEYS と同じ作り）
const _CATEGORY_KEYS := {
	"important": "information.category.important",
	"event": "information.category.event",
	"maintenance": "information.category.maintenance",
	"bug": "information.category.bug",
}
const _CATEGORY_COLORS := {
	"important": Color("#E5484D"),
	"event": Color("#3E8EF7"),
	"maintenance": Color("#F59E0B"),
	"bug": Color("#14B8A6"),
}
## 2 行目「カテゴリ｜公開日」の区切り（記号なので翻訳しない）
const _META_SEPARATOR := "｜"
## start_at（"Y-m-d H:i:s"。T 区切り・時刻なしも許す）の先頭の日付。例 "2026-12-05 09:00:00" → 2026・12・05
const _DATE_PATTERN := "^(\\d{4})-(\\d{2})-(\\d{2})"


## 「戻る」ボタン（.tscn 側は翻訳キーを text に置きエンジンの自動翻訳に任せるので、ここでは
## キーが正しく引けることだけを確かめる用途。notification_text.gd の back() と同じ扱い）。
static func back() -> String:
	return TranslationServer.translate("information.common.back")


## 画面タイトル「お知らせ」（.tscn 側は翻訳キーに任せる。上と同じ扱い）。
static func title() -> String:
	return TranslationServer.translate("information.list.title")


## 取り直し中のヘッダーの文言。
static func refreshing() -> String:
	return TranslationServer.translate("information.list.refreshing")


## 本文の取得中の文言（InformationBody の状態表示）。
static func loading() -> String:
	return TranslationServer.translate("information.body.loading")


## 「再試行」ボタン（.tscn 側は翻訳キーに任せる。back() と同じ扱い）。
static func retry() -> String:
	return TranslationServer.translate("information.common.retry")


## 一覧全体が 0 件のときの文。
static func empty() -> String:
	return TranslationServer.translate("information.list.empty")


## 選んだカテゴリだけが 0 件のときの文（一覧全体は 0 件でない。IN-P6）。
static func empty_category() -> String:
	return TranslationServer.translate("information.list.empty_category")


## 本文が取れたが表示できるものが無い（許可タグの外だけ）ときの文。規約の CONTENT_UNREADABLE_MESSAGE と同じ考え方
static func content_unreadable_message() -> String:
	return TranslationServer.translate("information.content_unreadable")


## カテゴリのラベル。未知・空は既定のラベル（information.category.unknown。日本語訳は「お知らせ」）。
static func category_label(category: String) -> String:
	if not _CATEGORY_KEYS.has(category):
		return TranslationServer.translate("information.category.unknown")
	return TranslationServer.translate(str(_CATEGORY_KEYS[category]))


## タブのラベル（category_label と同じ）。
static func tab_label(code: String) -> String:
	return category_label(code)


## カテゴリの帯の色。未知・空は灰。
static func category_color(category: String) -> Color:
	return _CATEGORY_COLORS.get(category, UNKNOWN_CATEGORY_COLOR)


## タブの文字。未読があれば「<ラベル> ●」（数字は出さない。人の決定）。
static func tab_text(label: String, has_unread: bool) -> String:
	return "%s %s" % [label, UNREAD_MARK] if has_unread else label


## start_at の先頭の日付を「YYYY/MM/DD」にする。文字列を切り出すだけで時差の変換はしない
## （UTC の日付。日本時間の 0〜9 時台の公開は 1 日前に見える。IN-U4）。読めない・空は空文字。
static func format_date(start_at: String) -> String:
	var matched := RegEx.create_from_string(_DATE_PATTERN).search(start_at)
	if matched == null:
		return ""
	return "%s/%s/%s" % [matched.get_string(1), matched.get_string(2), matched.get_string(3)]


## 2 行目「カテゴリ｜公開日」。日付が読めないときは区切りごと省く。
static func meta_line(item: SysInformation) -> String:
	var date := format_date(item.start_at)
	if date == "":
		return category_label(item.category)
	return category_label(item.category) + _META_SEPARATOR + date


## タイトルの表示。空は「（タイトルなし）」（information.list.no_title）。
static func title_text(title: String) -> String:
	return title if title != "" else TranslationServer.translate("information.list.no_title")


## 暗い紺のパネルの見た目（行・ヘッダー・タブ・帯・本文）。bg の不透明度は呼び出し側が決める。
static func panel_style(bg: Color = PANEL_BG, radius: int = 28) -> StyleBoxFlat:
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


## タブ（トグルボタン）を暗い紺の見た目にする。選択中は明るい青。
static func style_toggle(button: Button) -> void:
	var normal := panel_style(PANEL_BG, 20)
	var selected := panel_style(PANEL_SELECTED_BG, 20)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", normal)
	button.add_theme_stylebox_override("pressed", selected)
	button.add_theme_stylebox_override("hover_pressed", selected)
	button.add_theme_stylebox_override("disabled", panel_style(Color(PANEL_BG, 0.5), 20))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

## 通知画面の文言・分類のラベルと色・日時の整形・「未読 N 件」の文・パネルの見た目（client_design.md 1-3・1-5。純粋な関数）。
##
## 目的: 画面（presenter・行）が固定文字・色を持たず、ここから引く。単体テストで文言を確かめる。
## 分担: エラーの文は ErrorMessages.text に任せる（通知固有のエラーコードは無い。4-2）。
## 注意:
##   - 種別（type）ごとの個別の文は持たず、分類のラベルと帯の色だけ。タイトル・本文はサーバーの文面のまま出す（C4）。
##   - 未知・空の type は落とさず「通知」相当の既定ラベル・灰色で出す（実際には来ない保険）。
##   - パネルの色・角丸は、お知らせの InformationText と同じ値を持ち直している（他コンテキストの presentation は
##     参照できない。二重管理。見た目を変えるときは両方を直す）。
## 翻訳: client-localization（docs/design/client-localization/client_design.md 6 節 PR5）で tr() に移行した。
##       `*_text.gd` は `static func` だけで Node のインスタンスを持たないので、`tr()`（`Object.tr()`）ではなく
##       `TranslationServer.translate(key)` を使う（mailbox_text.gd・settings_text.gd と同じ理由）。
##       「未読 N 件」は差し込みが 1 つだけなので `%` 演算子をそのまま使う（5-1 節の既定案）。
class_name NotificationText
extends RefCounted

## 一覧の上限（サーバーの NotificationConst::LIST_LIMIT と一致させる二重管理）。
## 「未読 N 件」の N はこの値で切り捨てる（表示だけ。メモリの未読数は応答の値のまま。NC-U2）
const LIST_LIMIT := 100

## 未知・空の type の分類の帯の色（灰）
const UNKNOWN_COLOR := Color("#6C757D")
## 未読の「●」の色（お知らせ・メールと同じ水色）
const UNREAD_DOT_COLOR := Color(0.55, 0.85, 1.0, 1)
## 未読の「●」の印（言語に依存しない記号なので翻訳しない）
const UNREAD_MARK := "●"
## 暗い紺のパネル（ホーム・お知らせ・メールに合わせる）
const PANEL_BG := Color(0.07, 0.11, 0.2, 0.92)
const PANEL_BORDER := Color(0.45, 0.6, 0.85, 0.7)
const PANEL_SELECTED_BG := Color(0.2, 0.4, 0.7, 0.95)

const _META_SEPARATOR := "｜"
## created_at（"Y-m-d H:i:s"。T 区切りも許す）の月日と時刻。例 "2026-12-05 21:30:00" → 12・05・21・30
const _DATETIME_PATTERN := "^\\d{4}-(\\d{2})-(\\d{2})[ T](\\d{2}):(\\d{2})"

## 分類（friend / guild / mission / mailbox / system）の定義。toast.gd の絵文字の表と同じ 14 個の値を持つ
const _TYPE_GROUPS := {
	"friend_apply_received": "friend",
	"friend_apply_accepted": "friend",
	"guild_apply_received": "guild",
	"guild_apply_accepted": "guild",
	"guild_apply_rejected": "guild",
	"guild_member_joined": "guild",
	"guild_member_left": "guild",
	"guild_level_up": "guild",
	"mission_completed": "mission",
	"mission_reward_ready": "mission",
	"mailbox_received": "mailbox",
	"login_bonus_ready": "system",
	"system_announcement": "system",
	"maintenance_notice": "system",
}
## 分類 → 翻訳キー（値そのものは持たず、CSV〔assets/i18n/text.csv〕から引く）
const _GROUP_KEYS := {
	"friend": "notification.category.friend",
	"guild": "notification.category.guild",
	"mission": "notification.category.mission",
	"mailbox": "notification.category.mailbox",
	"system": "notification.category.system",
}
const _GROUP_COLORS := {
	"friend": Color("#3E8EF7"),
	"guild": Color("#F59E0B"),
	"mission": Color("#14B8A6"),
	"mailbox": Color("#A06BFF"),
	"system": Color("#6C757D"),
}


static func back() -> String:
	return TranslationServer.translate("notification.common.back")


static func title() -> String:
	return TranslationServer.translate("notification.list.title")


static func read_all() -> String:
	return TranslationServer.translate("notification.list.read_all")


static func refreshing() -> String:
	return TranslationServer.translate("notification.list.refreshing")


static func loading() -> String:
	return TranslationServer.translate("notification.list.loading")


static func retry() -> String:
	return TranslationServer.translate("notification.common.retry")


static func empty() -> String:
	return TranslationServer.translate("notification.list.empty")


## type の分類（friend / guild / mission / mailbox / system）。未知・空は空文字。
static func type_group(type: String) -> String:
	return str(_TYPE_GROUPS.get(type, ""))


## 分類のラベル。未知・空は既定のラベル（notification.category.unknown。日本語訳は「通知」）。
static func type_label(type: String) -> String:
	var group := type_group(type)
	if not _GROUP_KEYS.has(group):
		return TranslationServer.translate("notification.category.unknown")
	return TranslationServer.translate(str(_GROUP_KEYS[group]))


## 分類の帯の色。未知・空は灰。
static func type_color(type: String) -> Color:
	return _GROUP_COLORS.get(type_group(type), UNKNOWN_COLOR)


## 「未読 N 件」の文。unread_count が負（分からない）なら空。0 は「未読はありません」。
## N は LIST_LIMIT で切り捨てる（100 を超えても「未読 100 件」。「100+」にはしない）。
static func unread_text(unread_count: int) -> String:
	if unread_count < 0:
		return ""
	if unread_count == 0:
		return TranslationServer.translate("notification.list.unread_none")
	return (
		TranslationServer.translate("notification.list.unread_count")
		% mini(unread_count, LIST_LIMIT)
	)


## created_at を「MM/DD HH:mm」にする。文字列を切り出すだけで時差の変換はしない
## （UTC のまま。日本時間と 9 時間ずれて見える。NC-U3）。読めない・空は空文字。
static func format_datetime(created_at: String) -> String:
	var matched := RegEx.create_from_string(_DATETIME_PATTERN).search(created_at)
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


## 3 行目「分類のラベル｜MM/DD HH:mm」。日時が読めないときは区切りごと省く。
static func meta_line(item: NotificationItem) -> String:
	var datetime := format_datetime(item.created_at)
	if datetime == "":
		return type_label(item.type)
	return type_label(item.type) + _META_SEPARATOR + datetime


## タイトルの表示。空は「（タイトルなし）」。
static func title_text(title: String) -> String:
	return title if title != "" else TranslationServer.translate("notification.list.no_title")


## 暗い紺のパネルの見た目（行・ヘッダー・帯）。bg の不透明度は呼び出し側が決める。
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

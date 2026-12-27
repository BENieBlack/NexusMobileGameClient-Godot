## ホームに出す文字列を作る小さなヘルパー（client_design.md 1-3）。
##
## 目的: 表示の文言・桁区切り・時間の書式を presenter から分け、単体テストしやすくする。
##       値の決定は domain（HomeSummary・StaminaDisplay）で済んでいて、ここは文字列にするだけ。
## 翻訳: client-localization（docs/design/client-localization/client_design.md 6 節 PR10）で tr() に移行した。
##       `*_text.gd` は `static func` だけで Node のインスタンスを持たないので、`tr()`（`Object.tr()`）ではなく
##       `TranslationServer.translate(key)` を使う（mailbox_text.gd・notification_text.gd と同じ理由）。
##       「次の回復まで mm:ss」は差し込みが 1 つだけなので `%` 演算子をそのまま使う（5-1 節の既定案）。
class_name HomeText
extends RefCounted

## 値が無いときの表示（記号なので翻訳しない。UNREAD_MARK と同じ考え方）
const DASH := "-"

## 表示の最大値。超えた値は「+」を付けて頭打ちで出す（10-2a の桁あふれ・F13・N9。表示だけで、HomeSummary の値は変えない）
const COIN_DISPLAY_MAX := 99999999
const DIAMOND_DISPLAY_MAX := 999999


## 読み上げ用の名前（画面には文字を出さない。accessibility_name・tooltip_text に入れる。home-player-info 10-2）
static func mail_name() -> String:
	return TranslationServer.translate("player.home.mail_name")


static func notice_name() -> String:
	return TranslationServer.translate("player.home.notice_name")


static func notice_unread_name() -> String:
	return TranslationServer.translate("player.home.notice_unread_name")


static func notification_name() -> String:
	return TranslationServer.translate("player.home.notification_name")


static func notification_unread_name() -> String:
	return TranslationServer.translate("player.home.notification_unread_name")


static func login_bonus_name() -> String:
	return TranslationServer.translate("player.home.login_bonus_name")


static func gacha_name() -> String:
	return TranslationServer.translate("player.home.gacha_name")


## フッター（ホーム画面の下のボタン 5 つ。ガチャの文字は gacha_name と共通）
static func footer_train() -> String:
	return TranslationServer.translate("player.home.footer_train")


static func footer_party() -> String:
	return TranslationServer.translate("player.home.footer_party")


static func footer_home() -> String:
	return TranslationServer.translate("player.home.footer_home")


static func footer_shop() -> String:
	return TranslationServer.translate("player.home.footer_shop")


## 遷移先がまだ無いボタン（育成・編成・ショップ）を押したときの表示
static func footer_preparing() -> String:
	return TranslationServer.translate("player.home.footer_preparing")


static func stamina_name() -> String:
	return TranslationServer.translate("player.home.stamina_name")


static func coin_name() -> String:
	return TranslationServer.translate("player.home.coin_name")


static func diamond_name() -> String:
	return TranslationServer.translate("player.home.diamond_name")


## 最上段の「+」ボタンの読み上げ名（10-2。仮置き）。押しても何も起きない（残件 R1 で遷移を足すまで）
static func stamina_plus_name() -> String:
	return TranslationServer.translate("player.home.stamina_plus_name")


static func diamond_plus_name() -> String:
	return TranslationServer.translate("player.home.diamond_plus_name")


static func coin_plus_name() -> String:
	return TranslationServer.translate("player.home.coin_plus_name")


## 設定ボタン（client-localization client_design.md 1-2）
static func settings_name() -> String:
	return TranslationServer.translate("player.home.settings_name")


## スタミナのタップ領域の説明（押せることを読み上げに含める。見た目では見せない。10-2a・H-U14）
static func stamina_tap_description() -> String:
	return TranslationServer.translate("player.home.stamina_tap_description")


## 整数を 3 桁区切りにする（1000 → "1,000"。負数も扱う）。規則は共通部品 NumberText に 1 か所だけ置く。
static func format_number(value: int) -> String:
	return NumberText.format_number(value)


## レベル。未ログインは「-」、level が無ければ「Lv.-」。
static func level_text(summary: HomeSummary) -> String:
	if not summary.is_logged_in:
		return DASH
	if summary.level < 0:
		return "Lv.-"
	return "Lv.%d" % summary.level


static func coin_text(summary: HomeSummary) -> String:
	if not summary.is_logged_in:
		return DASH
	return format_capped(summary.coin, COIN_DISPLAY_MAX)


static func diamond_text(summary: HomeSummary) -> String:
	if not summary.is_logged_in:
		return DASH
	return format_capped(summary.diamond_total, DIAMOND_DISPLAY_MAX)


## 表示の最大値で頭打ちにして 3 桁区切りにする。最大値を超えたら「最大値+」、ちょうど最大値は「+」なし。
## 負の値は頭打ちしない（そのまま）。
static func format_capped(value: int, display_max: int) -> String:
	if value > display_max:
		return format_number(display_max) + "+"
	return format_number(value)


## スタミナの「現在値 / 最大値」。未ログイン・行なしは「-」、最大値が不明なら「42 / --」。
static func stamina_text(summary: HomeSummary, display: StaminaDisplay) -> String:
	if not summary.is_logged_in or not display.is_present:
		return DASH
	if display.max_stamina < 0:
		return "%d / --" % display.current
	return "%d / %d" % [display.current, display.max_stamina]


## 残り時間の文（「次の回復まで mm:ss」。1 時間以上は h:mm:ss）。ポップアップの中で使う。
## 出さないとき（seconds_to_next が負）は空文字。
static func remain_text(display: StaminaDisplay) -> String:
	if display.seconds_to_next < 0:
		return ""
	return (
		TranslationServer.translate("player.home.remain_text")
		% format_duration(display.seconds_to_next)
	)


## スタミナのポップアップの満タンの文（「スタミナは満タンです」）。
static func stamina_full_text() -> String:
	return TranslationServer.translate("player.home.stamina_full_text")


## スタミナのポップアップの、残り時間が出せないときの文（「回復までの時間は表示できません」）。
static func stamina_unknown_text() -> String:
	return TranslationServer.translate("player.home.stamina_unknown_text")


## スタミナのポップアップの文（10-2a）。回復中は remain_text、満タン（現在値が最大値以上）は stamina_full_text、
## それ以外で残り時間が無い（回復間隔・最大値が不明など）は stamina_unknown_text。
## スタミナの行が無いときは空文字（呼び出し側が開かない）。
static func stamina_popup_text(display: StaminaDisplay) -> String:
	if not display.is_present:
		return ""
	var remain := remain_text(display)
	if remain != "":
		return remain
	if display.max_stamina >= 0 and display.current >= display.max_stamina:
		return stamina_full_text()
	return stamina_unknown_text()


## 秒を mm:ss にする。1 時間以上は h:mm:ss。
static func format_duration(seconds: int) -> String:
	var total := maxi(0, seconds)
	@warning_ignore("integer_division")
	var hours := total / 3600
	@warning_ignore("integer_division")
	var minutes := (total % 3600) / 60
	var secs := total % 60
	if hours > 0:
		return "%d:%02d:%02d" % [hours, minutes, secs]
	return "%02d:%02d" % [minutes, secs]

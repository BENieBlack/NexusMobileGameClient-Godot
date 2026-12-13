## ホームに出す文字列を作る小さなヘルパー（client_design.md 1-3）。
##
## 目的: 表示の文言・桁区切り・時間の書式を presenter から分け、単体テストしやすくする。
##       値の決定は domain（HomeSummary・StaminaDisplay）で済んでいて、ここは文字列にするだけ。
class_name HomeText
extends RefCounted

## 値が無いときの表示
const DASH := "-"

## 読み上げ用の名前（画面には文字を出さない。accessibility_name・tooltip_text に入れる。home-player-info 10-2）
const MAIL_NAME := "メール"
const NOTICE_NAME := "お知らせ"
const NOTICE_UNREAD_NAME := "お知らせ（未読あり）"
const NOTIFICATION_NAME := "通知"
const NOTIFICATION_UNREAD_NAME := "通知（未読あり）"
const LOGIN_BONUS_NAME := "ログインボーナス"
const STAMINA_NAME := "スタミナ"
const COIN_NAME := "コイン"
const DIAMOND_NAME := "ダイヤ"
## 設定ボタン（client-localization client_design.md 1-2）
const SETTINGS_NAME := "設定"
## スタミナのタップ領域の説明（押せることを読み上げに含める。見た目では見せない。10-2a・H-U14）
const STAMINA_TAP_DESCRIPTION := "タップすると次の回復までの時間を表示します"

## 表示の最大値。超えた値は「+」を付けて頭打ちで出す（10-2a の桁あふれ・F13・N9。表示だけで、HomeSummary の値は変えない）
const COIN_DISPLAY_MAX := 999999999
const DIAMOND_DISPLAY_MAX := 999999

## ポップアップの文（満タン・時間が出せないとき。回復中は remain_text）
const STAMINA_FULL_TEXT := "スタミナは満タンです"
const STAMINA_UNKNOWN_TEXT := "回復までの時間は表示できません"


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
	return "次の回復まで " + format_duration(display.seconds_to_next)


## スタミナのポップアップの文（10-2a）。回復中は remain_text、満タン（現在値が最大値以上）は「スタミナは満タンです」、
## それ以外で残り時間が無い（回復間隔・最大値が不明など）は「回復までの時間は表示できません」。
## スタミナの行が無いときは空文字（呼び出し側が開かない）。
static func stamina_popup_text(display: StaminaDisplay) -> String:
	if not display.is_present:
		return ""
	var remain := remain_text(display)
	if remain != "":
		return remain
	if display.max_stamina >= 0 and display.current >= display.max_stamina:
		return STAMINA_FULL_TEXT
	return STAMINA_UNKNOWN_TEXT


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

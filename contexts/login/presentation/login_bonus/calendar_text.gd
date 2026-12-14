## カレンダー画面の固定文字を作る静的関数（client_design.md 1-3・1-2）。
##
## 目的: 「N 日目」「＋n」「VIP ボーナス　VIP n」などの文字を 1 か所に置き、presenter・部品・テストが同じ文字を使う。
##       数量の桁区切りは NumberText（ホームと同じ規則）。
## 名前はマスに出さない（C3）。名前は「今日配られた報酬」の行だけ（LoginBonusText.build_row_text）。
## 翻訳: client-localization（docs/design/client-localization/client_design.md 6 節 PR6）で tr() に移行した。
##       `*_text.gd` は `static func` だけで Node のインスタンスを持たないので、`tr()`（`Object.tr()`）ではなく
##       `TranslationServer.translate(key)` を使う（mailbox_text.gd・settings_text.gd と同じ理由）。
##       「N 日目」は差し込みが 1 つだけなので `%` 演算子をそのまま使う（5-1 節の既定案）。
##       「＋n」・「xN」は言語に依存しない記号・ASCII の組み立てなので翻訳しない（他コンテキストの数量表記と同じ）。
class_name CalendarText
extends RefCounted


## 通常の段の見出し。
static func normal_header() -> String:
	return TranslationServer.translate("login.calendar.normal_header")


## VIP の段の見出し（レベルなし）。
static func vip_header() -> String:
	return TranslationServer.translate("login.calendar.vip_header")


## 今日すでに受け取り済みのときの再表示の旨。
static func received_notice() -> String:
	return TranslationServer.translate("login.calendar.received_notice")


## 「今日配られた報酬」の行の見出し。
static func rewards_header() -> String:
	return TranslationServer.translate("login.calendar.rewards_header")


## 読み込み中の文言。
static func loading() -> String:
	return TranslationServer.translate("login.calendar.loading")


## 今日のマスに出す「今日」の印。
static func today_badge() -> String:
	return TranslationServer.translate("login.calendar.today_badge")


## 「N 日目」。
static func day_text(day: int) -> String:
	return TranslationServer.translate("login.calendar.day_text") % day


## マスの数量。例: 1500 → "x1,500"（報酬の行の「名前 x数量」と記号を揃える）。
static func quantity_text(quantity: int) -> String:
	return "x" + NumberText.format_number(quantity)


## 1 日に複数の報酬があるときの「＋n」（n = 件数 − 1。Q14）。全角のプラス。
static func extra_text(extra_count: int) -> String:
	return "＋%d" % extra_count


## 段の見出し。VIP は「VIP ボーナス　VIP n」（n はサーバーが返す対象レベル。0 なら「VIP ボーナス」だけ）。
static func stage_header(is_vip: bool, vip_level: int) -> String:
	if not is_vip:
		return normal_header()
	if vip_level <= 0:
		return vip_header()
	# 区切りは全角スペース（設計 1-2 の表記。記号なので翻訳しない）
	return "%s　VIP %d" % [vip_header(), vip_level]

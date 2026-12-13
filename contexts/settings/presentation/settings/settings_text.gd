## 設定画面の文言（client_design.md 1-1・2-3・5-1）。
##
## 新規画面なので最初から翻訳を使う（既存画面のような const → static func の機械的な移行はしない）。
## **PR1 の試作で判明した点（8 節未解決点 3 の実測。設計の想定と異なった）**: `tr()` は
## `Object.tr()`（インスタンスメソッド）なので、`RefCounted` のインスタンスからは呼べるが
## **`static func` からは呼べない**（"Cannot call non-static function "tr()" from the static
## function" でスクリプトのコンパイルが落ちる）。`*_text.gd` はどれも `static func` で書く規約
## （architecture.md 6 節）なので、ここでは `tr()` ではなく `TranslationServer.translate(key)`
## を使う（インスタンス不要。実測で `tr()` と同じ結果を返すことを確認済み）。
## 言語名のラベル（「日本語」「English」）は翻訳しない（固定の native 表記。どの言語の UI からでも
## 自分の言語を見つけられるようにするため。5-1 節）。
## パネルの見た目は mailbox・notification・information と同じ値（NotificationText.panel_style() などと
## 二重管理。見た目を変えるときは全画面を直す。他コンテキストの presentation は参照できないため）。
class_name SettingsText
extends RefCounted

## 言語名のラベル（翻訳しない）
const JAPANESE_LABEL := "日本語"
const ENGLISH_LABEL := "English"

## 暗い紺のパネル（ホーム・お知らせ・メール・通知と同じ色）
const PANEL_BG := Color(0.07, 0.11, 0.2, 0.92)
const PANEL_BORDER := Color(0.45, 0.6, 0.85, 0.7)


static func title() -> String:
	return TranslationServer.translate("settings.title")


static func language_label() -> String:
	return TranslationServer.translate("settings.language_label")


static func back() -> String:
	return TranslationServer.translate("settings.back")


## 暗い紺のパネルの見た目（ヘッダー・言語の節）。
static func panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL_BG
	style.set_corner_radius_all(28)
	style.set_border_width_all(3)
	style.border_color = PANEL_BORDER
	style.content_margin_left = 24.0
	style.content_margin_right = 24.0
	style.content_margin_top = 16.0
	style.content_margin_bottom = 16.0
	return style

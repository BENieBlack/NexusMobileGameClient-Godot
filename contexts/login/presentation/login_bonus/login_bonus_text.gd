## ログインボーナス画面の固定文字（client_design.md 1-3 の文字の画面・3-2 の「今日配られた報酬」の行・6 節の
## タップの案内・取り直し後の Toast）。
##
## 目的: login_bonus_presenter.gd から、報酬 1 件の文字と文字の画面の全文の組み立て（画面を作らない純粋な静的関数）、
##       および画面の固定の案内文を切り出した。文字の画面の 1 行と、報酬の行の部品（reward_row）が同じ規則を使う。
## 翻訳: client-localization（docs/design/client-localization/client_design.md 6 節 PR6）で tr() に移行した。
##       `*_text.gd` は `static func` だけで Node のインスタンスを持たないので、`tr()`（`Object.tr()`）ではなく
##       `TranslationServer.translate(key)` を使う（mailbox_text.gd・settings_text.gd と同じ理由）。
##       無償ダイヤの既定の表示名（旧 `LoginBonus.FREE_DIAMOND_FALLBACK_NAME`）は、domain のエンティティに
##       `TranslationServer` を呼ばせず、ここ（presentation 層）で翻訳する（architecture.md 2 節: domain は
##       `RefCounted` だけで書き、エンジン起動なしで単体テストできる状態を保つ。`TranslationServer` は UI 層の
##       仕組みなので、文言の決定は呼び出し元の presentation に寄せた。設計の仮置き。8 節参照）。
class_name LoginBonusText
extends RefCounted


## 表示する文を組み立てる。受取なしなら受け取り済みの文言。
static func build_text(displays: Array[LoginBonusDisplay]) -> String:
	if displays.is_empty():
		return TranslationServer.translate("login.bonus.fallback_received")
	var lines: Array[String] = [TranslationServer.translate("login.bonus.fallback_header")]
	for display in displays:
		lines.append("  " + build_row_text(display))
	return "\n".join(lines)


## 報酬 1 件の文字（先頭の字下げなし）。文字の画面の 1 行と、「今日配られた報酬」の行（reward_row）が共用する。
## metadata に grade があるときだけグレードを添える（課金ボーナスの metadata は {"is_paid": true} などで、grade があるとは限らない）。
## 名前が決まる行（マスターの名前・無償ダイヤの固定名）は「名前 x数量」、それ以外は「種別 (ID:…) x数量」。
static func build_row_text(display: LoginBonusDisplay) -> String:
	var bonus := display.bonus
	var name := _display_name(display)
	# 名前がある行は ID を出さない（ID のままより読みやすいため。設計 3-2）
	var head := name if name != "" else "%s (ID:%s)" % [_resource_type_label(bonus.type), bonus.id]
	if bonus.has_grade():
		return (
			TranslationServer.translate("login.bonus.grade_row")
			% [head, int(bonus.metadata["grade"]), bonus.amount]
		)
	return "%s x%d" % [head, bonus.amount]


## 画面タップの案内文（アニメーション中でないときに TapLabel へ出す）。
static func tap_hint() -> String:
	return TranslationServer.translate("login.bonus.tap_hint")


## 業務エラー後の取り直しが済んだときの Toast。
static func refreshed_toast() -> String:
	return TranslationServer.translate("login.bonus.refreshed_toast")


## 画面のタイトル（.tscn 側は翻訳キーを text に置きエンジンの自動翻訳に任せるので、ここでは
## キーが正しく引けることだけを確かめる用途。notification_text.gd の back()・title() と同じ扱い）。
static func title() -> String:
	return TranslationServer.translate("login.bonus.title")


## 「再試行」ボタン（.tscn 側は翻訳キーに任せる。上と同じ扱い）。
static func retry() -> String:
	return TranslationServer.translate("login.bonus.retry")


## 受け取りボタンの表示（通常）。ReceiveSlot の押せる状態。
static func receive() -> String:
	return TranslationServer.translate("login.bonus.receive")


## 受け取りボタンの表示（送信中）。二重送信の防止中。
static func receiving() -> String:
	return TranslationServer.translate("login.bonus.receiving")


## 名前で出せる行の名前を返す。出せない行は空文字（種別と ID の形で出す）。
## 優先: マスターの名前 → 無償ダイヤの固定名（マスターが同梱 DB・名前行なしでも「アイテム (ID:free_diamond)」にしない）。
static func _display_name(display: LoginBonusDisplay) -> String:
	if display.item_name != "":
		return display.item_name
	if display.bonus.is_free_diamond():
		return TranslationServer.translate("login.bonus.free_diamond_fallback_name")
	return ""


## リソースの種別を表示用の文字にする。未知の種別（旧 diamond・paid_diamond を含む）はそのまま出す
## （旧クライアント互換の特別扱いはしない。設計 3-2・P3）。
static func _resource_type_label(type: String) -> String:
	match type:
		"gold":
			return TranslationServer.translate("login.bonus.resource_type_gold")
		"stamina":
			return TranslationServer.translate("login.bonus.resource_type_stamina")
		"unit":
			return TranslationServer.translate("login.bonus.resource_type_unit")
		"equipment":
			return TranslationServer.translate("login.bonus.resource_type_equipment")
		"item":
			return TranslationServer.translate("login.bonus.resource_type_item")
		_:
			return type

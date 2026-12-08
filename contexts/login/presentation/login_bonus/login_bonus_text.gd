## ログインボーナスの報酬の文字の組み立て（client_design.md 1-3 の文字の画面・3-2 の「今日配られた報酬」の行）。
##
## 目的: login_bonus_presenter.gd から、報酬 1 件の文字と文字の画面の全文の組み立て（画面を作らない純粋な静的関数）を切り出した。
##       文字の画面の 1 行と、報酬の行の部品（reward_row）が同じ規則を使う。
class_name LoginBonusText
extends RefCounted


## 表示する文を組み立てる。受取なしなら受け取り済みの文言。
static func build_text(displays: Array[LoginBonusDisplay]) -> String:
	if displays.is_empty():
		return "本日のログインボーナス\nは受け取り済みです"
	var lines: Array[String] = ["ログインボーナス!"]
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
		return "%s グレード%d x%d" % [head, int(bonus.metadata["grade"]), bonus.amount]
	return "%s x%d" % [head, bonus.amount]


## 名前で出せる行の名前を返す。出せない行は空文字（種別と ID の形で出す）。
## 優先: マスターの名前 → 無償ダイヤの固定名（マスターが同梱 DB・名前行なしでも「アイテム (ID:free_diamond)」にしない）。
static func _display_name(display: LoginBonusDisplay) -> String:
	if display.item_name != "":
		return display.item_name
	if display.bonus.is_free_diamond():
		return LoginBonus.FREE_DIAMOND_FALLBACK_NAME
	return ""


## リソースの種別を表示用の文字にする。未知の種別（旧 diamond・paid_diamond を含む）はそのまま出す
## （旧クライアント互換の特別扱いはしない。設計 3-2・P3）。
static func _resource_type_label(type: String) -> String:
	match type:
		"gold":
			return "ゴールド"
		"stamina":
			return "スタミナ"
		"unit":
			return "ユニット"
		"equipment":
			return "装備"
		"item":
			return "アイテム"
		_:
			return type

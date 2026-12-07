## お知らせ 1 件（一覧の 1 要素。login の information_list と POST /information/list で同じ項目。client_design.md 4-4）。
##
## 目的: 辞書から値を読む規則を from_dict に一本化する。login 経由（LoginResponse が parse_list で作り、
##       ApplyLoginInformationUseCase が受ける）と取り直し（InformationListResponse）の
##       両方が同じ規則を通る。読み取りだけで、Node・FileAccess に依存しない（D2）。
## 読む項目（項目名の正はサーバーの api.md）: sys_information_id・title・category・url・start_at。
##   end_at・display_order は読まない（公開中の再判定も並べ替えもしない。順はサーバーのまま）。
## null・欠落・型違い: ID が数値でないときだけ行ごと捨てる（from_dict が null）。ほかの文字列は空文字にする。
##   category の未知の値はそのまま持つ（ラベルは表示側が「お知らせ」にする）。
class_name SysInformation
extends RefCounted

var id: int = 0
var title: String = ""
var category: String = ""
## 本文の URL（絶対 URL か "/" 始まりの相対パス）。空のときは本文を開いても通信しない
var url: String = ""
## 公開日（Y-m-d H:i:s・UTC）。空なら日付を出さない
var start_at: String = ""


func _init(
	p_id: int = 0,
	p_title: String = "",
	p_category: String = "",
	p_url: String = "",
	p_start_at: String = ""
) -> void:
	id = p_id
	title = p_title
	category = p_category
	url = p_url
	start_at = p_start_at


## 1 件の辞書から作る。ID が無い・数値でないときは null（呼び出し側がその行を捨てる）。
## Godot は JSON の数値を float で持つので、ID は int に直す。
static func from_dict(data: Dictionary) -> SysInformation:
	var raw_id: Variant = data.get("sys_information_id", null)
	if not (raw_id is int or raw_id is float):
		return null
	return SysInformation.new(
		int(raw_id),
		_string_of(data.get("title", null)),
		_string_of(data.get("category", null)),
		_string_of(data.get("url", null)),
		_string_of(data.get("start_at", null))
	)


## 配列（応答の information_list）から作る。辞書でない要素・ID が数値でない行は捨て、同じ ID が重複したら
## 最初の 1 件だけを残す（既読の整理と行の対応を壊さないため）。順序は入力のまま。捨てた件数は警告に出す。
static func parse_list(rows: Array) -> Array[SysInformation]:
	var items: Array[SysInformation] = []
	var seen := {}
	var dropped := 0
	for row in rows:
		var item: SysInformation = null
		if row is Dictionary:
			item = from_dict(row)
		if item == null or seen.has(item.id):
			dropped += 1
			continue
		seen[item.id] = true
		items.append(item)
	if dropped > 0:
		push_warning("お知らせの一覧で読めない行・重複を %d 件捨てました" % dropped)
	return items


## 文字列だけを受け取る。null・欠落・文字列でない値は空文字。
static func _string_of(value: Variant) -> String:
	return value if value is String else ""

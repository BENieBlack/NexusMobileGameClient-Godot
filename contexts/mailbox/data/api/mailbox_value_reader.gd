## メール API の応答の値を、null・型違いに強く読む小さな関数群（腐敗防止層の共用部品）。
##
## 3 つの Response（一覧・単体・一括）が同じ規則で読めるようにまとめた（client_design.md 4-3）。
## JSON の数値は float で来るので int() に直す。
class_name MailboxValueReader
extends RefCounted


## 文字列。null・欠落 → 空文字。それ以外は str() で文字列にする（ID が数値で来ても読める）。
static func string_of(value: Variant) -> String:
	return "" if value == null else str(value)


## 整数。数値以外（null・文字列）は 0。
static func int_of(value: Variant) -> int:
	if value is int or value is float:
		return int(value)
	return 0


## 真偽値。true か 0 以外の数 → 真、それ以外（null・文字列・false・0）→ 偽。
static func bool_of(value: Variant) -> bool:
	if value is bool:
		return value
	if value is int or value is float:
		return value != 0
	return false


## 辞書。D6・D7: PHP の空の配列が [] で来るので、配列（空）→ 空の辞書（警告を出さない）。
## 辞書 → そのまま。null・欠落・その他 → 空の辞書。
static func dict_of(data: Dictionary, key: String) -> Dictionary:
	var value: Variant = data.get(key, null)
	if value is Dictionary:
		return value
	return {}


## type・id・amount の行の一覧（received_content_list・delivery_content_list）を MailContent にする。
## キー無し・null・型違い → 空配列。辞書でない行は捨てる。id は文字列に直す。
static func contents_of_result_list(data: Dictionary, key: String) -> Array[MailContent]:
	var contents: Array[MailContent] = []
	var value: Variant = data.get(key, null)
	if not (value is Array):
		return contents
	for row in value:
		if not (row is Dictionary):
			continue
		contents.append(
			MailContent.new(
				string_of(row.get("type", null)),
				string_of(row.get("id", null)),
				int_of(row.get("amount", null))
			)
		)
	return contents

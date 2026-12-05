## POST /information/list の応答の型（腐敗防止層。client_design.md 4-4。項目の正はサーバーの api.md）。
##
## 取り出し（どのキーが欠けても失敗にしない）:
##   information_list  配列。キー無し・null・配列でない → 空（取り直しとしては成功。型違いは JsonReader が警告を出す）。
##                     行ごとの読み方（辞書でない・ID が数値でない行は捨てる、重複 ID は最初の 1 件、
##                     title・category・url・start_at の null・欠落・型違いは空文字、未知の category はそのまま）は
##                     InformationItem.parse_list に一本化している（login 経由の一覧と同じ規則）。
## 読まない項目: end_at・display_order・published_at（順はサーバーのまま。並べ替えも公開中の再判定もしない）
class_name InformationListResponse
extends RefCounted

var items: Array[InformationItem] = []


static func from_dict(data: Dictionary) -> InformationListResponse:
	var response := InformationListResponse.new()
	response.items = InformationItem.parse_list(JsonReader.get_array(data, "information_list"))
	return response


func to_domain() -> Array[InformationItem]:
	return items

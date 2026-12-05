## お知らせの UseCase のテスト用の偽物（Repository）。呼び出しを記録する。
class_name FakeInformationRepositories
extends RefCounted


## InformationItem を手早く作る。
static func item(id: int, category: String = "important") -> InformationItem:
	return InformationItem.new(
		id, "t%d" % id, category, "/information/%d.html" % id, "2026-12-05 00:00:00"
	)


## 偽のお知らせ一覧 API。result を返し、呼び出し回数を数える。
class FakeList:
	extends InformationListRepository
	var result: FetchInformationListResult = FetchInformationListResult.new()
	var count: int = 0

	func fetch_list() -> FetchInformationListResult:
		count += 1
		return result


## 偽の本文取得。result を返し、渡された url を記録する。
class FakeBody:
	extends InformationBodyRepository
	var result: FetchInformationBodyResult = FetchInformationBodyResult.new("<p>x</p>")
	var urls: Array[String] = []

	func fetch_body(url: String) -> FetchInformationBodyResult:
		urls.append(url)
		return result


## 偽の既読（メモリだけ）。retain_only の呼び出しを記録する（0 件で呼ばれないことの確認用）。
class FakeRead:
	extends InformationReadRepository
	var ids: Dictionary = {}
	## retain_only に渡された ID の配列（呼び出しごと）
	var retain_calls: Array = []

	func is_read(id: int) -> bool:
		return ids.has(id)

	func read_ids() -> Array[int]:
		var out: Array[int] = []
		for id: int in ids:
			out.append(id)
		out.sort()
		return out

	func mark_read(id: int) -> void:
		ids[id] = true

	func retain_only(keep: Array[int]) -> void:
		retain_calls.append(keep)
		for id: int in ids.keys():
			if not keep.has(id):
				ids.erase(id)

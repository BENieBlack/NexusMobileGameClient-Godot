## お知らせ一覧の保持先（InformationRepository の実装。メモリのみ）。
##
## 目的: login の一覧・取り直しの結果を、画面とホームのバッジが読むまで持つ。永続化しない。
##       セッション切れ（EventBus.session_expired。AppContext が受け手）で clear() する。
class_name LocalInformationRepository
extends InformationRepository

var _items: Array[InformationItem] = []


func replace(items: Array[InformationItem]) -> void:
	_items = items.duplicate()


## 呼び出し側が並べ替えても、メモリの一覧は変わらない（複製を返す）。
func list() -> Array[InformationItem]:
	return _items.duplicate()


func clear() -> void:
	_items = []

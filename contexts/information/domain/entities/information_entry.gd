## 画面が使う 1 件（お知らせ＋未読か）。GetInformationListUseCase が、メモリの一覧と端末の既読から作る。
class_name InformationEntry
extends RefCounted

var item: InformationItem
var is_unread: bool = false


func _init(p_item: InformationItem = null, p_is_unread: bool = false) -> void:
	item = p_item if p_item != null else InformationItem.new()
	is_unread = p_is_unread

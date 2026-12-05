## POST /information/list の結果。成功なら items（サーバーの順のまま）、失敗は error（AppError）。
class_name FetchInformationListResult
extends Result

var items: Array[InformationItem] = []


func _init(p_error: AppError = null, p_items: Array[InformationItem] = []) -> void:
	super(p_error == null, p_error)
	items = p_items

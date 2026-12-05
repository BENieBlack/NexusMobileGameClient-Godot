## お知らせの本文（HTML）の取得結果。成功なら html、失敗は error（AppError）。
class_name FetchInformationBodyResult
extends Result

var html: String = ""


func _init(p_html: String = "", p_error: AppError = null) -> void:
	super(p_error == null, p_error)
	html = p_html

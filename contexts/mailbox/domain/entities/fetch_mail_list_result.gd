## POST /mailbox/list の結果。成功なら mail_list、失敗は error（AppError）。
class_name FetchMailListResult
extends Result

var mail_list: MailList = MailList.new()


func _init(p_error: AppError = null, p_mail_list: MailList = null) -> void:
	super(p_error == null, p_error)
	if p_mail_list != null:
		mail_list = p_mail_list

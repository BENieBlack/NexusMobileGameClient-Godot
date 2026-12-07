## 一括受け取り（POST /mailbox/receive_all）の結果。
##
## 項目:
##   total_count        受け取ったメールの数
##   contents           delivery_content_list（メールごと・添付ごとに 1 件。同じ種別・ID が並ぶ）。無いときは空
##   updated_resources  updated_resources（UpdatedResources。D7 の [] は何も持たない値に直し済み）
##   views              表示用の値（合算前。UseCase が作る。合算は表示側）
## skipped_count・received_trx_mailbox_id_list・delivery_summary は使わない（N5・MB-U1）。
## 失敗は error。受け取るものが無いときは 20001（呼び出し側が文を決める）。
class_name ReceiveAllMailResult
extends Result

var total_count: int = 0
var contents: Array[MailContent] = []
var updated_resources: UpdatedResources = UpdatedResources.new()
var views: Array[MailContentView] = []


func _init(
	p_error: AppError = null,
	p_total_count: int = 0,
	p_contents: Array[MailContent] = [],
	p_updated_resources: UpdatedResources = UpdatedResources.new()
) -> void:
	super(p_error == null, p_error)
	total_count = p_total_count
	contents = p_contents
	updated_resources = p_updated_resources

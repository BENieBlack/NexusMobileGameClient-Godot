## 単体の受け取り（open → receive）の結果。
##
## 項目:
##   failed_step        失敗した段階（成功は NONE）。presenter が再試行で使うキーを選ぶ（4-2）
##   contents           receive 応答の received_content_list（type→content_type・id→content_mst_id。
##                      Repository が入れる。UseCase が views に直す）
##   updated_resources  receive 応答の updated_resources（UpdatedResources。D7 の [] は何も持たない値に直し済み）
##   views              表示用の値（UseCase が作る）
## 失敗は error（AppError）。メール固有のエラーは error_code で分類する（MailboxError）。
class_name ReceiveMailResult
extends Result

enum FailedStep { NONE, OPEN, RECEIVE }

var failed_step: FailedStep = FailedStep.NONE
var contents: Array[MailContent] = []
var updated_resources: UpdatedResources = UpdatedResources.new()
var views: Array[MailContentView] = []


func _init(
	p_error: AppError = null,
	p_contents: Array[MailContent] = [],
	p_updated_resources: UpdatedResources = UpdatedResources.new(),
	p_failed_step: FailedStep = FailedStep.NONE
) -> void:
	super(p_error == null, p_error)
	contents = p_contents
	updated_resources = p_updated_resources
	failed_step = p_failed_step

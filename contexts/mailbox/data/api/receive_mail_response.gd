## POST /mailbox/receive の応答の型（腐敗防止層。client_design.md 4-3）。
##
## 取り出し:
##   received_content_list  type・id・amount の行（添付なしは []）。キー無し・null → 空。id は文字列に直す
##   updated_resources      D7: 変化が無いと [] 、あるとオブジェクト。UpdatedResources に変換する
##                          （UpdatedResourcesResponse）。
##                          [] ・null・欠落は何も持たない値（現状維持）
## 使わない: trx_mailbox_id・is_received（照合のみ）
class_name ReceiveMailResponse
extends RefCounted

var contents: Array[MailContent] = []
var updated_resources: UpdatedResources = UpdatedResources.new()


static func from_dict(data: Dictionary) -> ReceiveMailResponse:
	var response := ReceiveMailResponse.new()
	response.contents = MailboxValueReader.contents_of_result_list(data, "received_content_list")
	response.updated_resources = UpdatedResourcesResponse.from_variant(
		data.get("updated_resources", null)
	)
	return response


func to_domain() -> ReceiveMailResult:
	return ReceiveMailResult.new(null, contents, updated_resources)

## POST /mailbox/receive_all の応答の型（腐敗防止層。client_design.md 4-3）。
##
## 取り出し:
##   total_count            数値でない・欠落 → 0
##   delivery_content_list  キーごと無いことがある（添付が 1 件も無いとき）→ 空。メールごと・添付ごとに 1 件
##   updated_resources      D7: [] なら何も持たない UpdatedResources（UpdatedResourcesResponse。警告なし）
## 使わない: received_trx_mailbox_id_list・skipped_count・delivery_summary（N5・MB-U1。
##   delivery_summary の before_amount・after_amount は当てにならない）
class_name ReceiveAllMailResponse
extends RefCounted

var total_count: int = 0
var contents: Array[MailContent] = []
var updated_resources: UpdatedResources = UpdatedResources.new()


static func from_dict(data: Dictionary) -> ReceiveAllMailResponse:
	var response := ReceiveAllMailResponse.new()
	response.total_count = MailboxValueReader.int_of(data.get("total_count", null))
	response.contents = MailboxValueReader.contents_of_result_list(data, "delivery_content_list")
	response.updated_resources = UpdatedResourcesResponse.from_variant(
		data.get("updated_resources", null)
	)
	return response


func to_domain() -> ReceiveAllMailResult:
	return ReceiveAllMailResult.new(null, total_count, contents, updated_resources)

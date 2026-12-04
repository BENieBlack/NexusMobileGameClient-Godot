## POST /mailbox/list の応答の型（腐敗防止層。client_design.md 4-3。項目の正はサーバーの api.md）。
##
## 取り出し（どのキーが欠けても失敗にしない）:
##   mailbox_list   配列。キー無し・null・配列でない → 空。辞書でない行・trx_mailbox_id が数値でない行は捨てて警告
##   unread_counts  D6: 0 件のとき [] 、1 件以上でオブジェクト。配列 → 空の辞書（警告なし）、辞書 → 値を int()、
##                  数値でない値は 0、null・欠落 → 空の辞書
##   total_unread   数値でない・欠落 → 0
##   行の項目        null・欠落は空文字・偽。真偽値は 0/1 の整数でも読む。is_unread が欠けたら偽
##   content_list   添付。数量 0 は除く（ここで除く。MailItem は除いた後だけを持つ）。未知の種別でも落とさない
## 読まない項目: category_icon・priority_icon・content_type_icon（絵文字）・sender_id・sender_type・icon_url・
##   is_opened（is_unread を使う。Q9）・sort_desc・has_content（添付の有無は contents が空かで決める）
class_name MailboxListResponse
extends RefCounted

var mails: Array[MailItem] = []
var unread_counts: Dictionary = {}
var total_unread: int = 0


static func from_dict(data: Dictionary) -> MailboxListResponse:
	var response := MailboxListResponse.new()
	response.mails = _parse_mails(data)
	response.unread_counts = _parse_unread_counts(data)
	response.total_unread = MailboxValueReader.int_of(data.get("total_unread", null))
	return response


func to_domain() -> MailList:
	return MailList.new(mails, unread_counts, total_unread)


static func _parse_mails(data: Dictionary) -> Array[MailItem]:
	var mails_out: Array[MailItem] = []
	var rows := JsonReader.get_array(data, "mailbox_list")
	var dropped := 0
	for row in rows:
		var mail := _parse_mail(row)
		if mail == null:
			dropped += 1
			continue
		mails_out.append(mail)
	if dropped > 0:
		push_warning("メールの一覧で読めない行を %d 件捨てました" % dropped)
	return mails_out


## 1 行 → MailItem。辞書でない・trx_mailbox_id が数値でない行は null。
static func _parse_mail(row: Variant) -> MailItem:
	if not (row is Dictionary):
		return null
	var d: Dictionary = row
	var id: Variant = d.get("trx_mailbox_id", null)
	if not (id is int or id is float):
		return null
	var mail := MailItem.new()
	mail.trx_mailbox_id = int(id)
	mail.mst_mailbox_id = MailboxValueReader.string_of(d.get("mst_mailbox_id", null))
	mail.title = MailboxValueReader.string_of(d.get("title", null))
	mail.body = MailboxValueReader.string_of(d.get("body", null))
	mail.category = MailboxValueReader.string_of(d.get("category", null))
	mail.category_label = MailboxValueReader.string_of(d.get("category_label", null))
	mail.priority = MailboxValueReader.string_of(d.get("priority", null))
	mail.priority_label = MailboxValueReader.string_of(d.get("priority_label", null))
	mail.priority_color = MailboxValueReader.string_of(d.get("priority_color", null))
	mail.sender_type_label = MailboxValueReader.string_of(d.get("sender_type_label", null))
	mail.sender_name = MailboxValueReader.string_of(d.get("sender_name", null))
	mail.is_unread = MailboxValueReader.bool_of(d.get("is_unread", null))
	mail.is_received = MailboxValueReader.bool_of(d.get("is_received", null))
	mail.is_protected = MailboxValueReader.bool_of(d.get("is_protected", null))
	mail.is_expired = MailboxValueReader.bool_of(d.get("is_expired", null))
	mail.expires_at = MailboxValueReader.string_of(d.get("expires_at", null))
	mail.read_at = MailboxValueReader.string_of(d.get("read_at", null))
	mail.received_at = MailboxValueReader.string_of(d.get("received_at", null))
	mail.created_at = MailboxValueReader.string_of(d.get("created_at", null))
	mail.contents = _parse_contents(d)
	return mail


## content_list → 数量 0 を除いた添付。辞書でない行は捨てる。
static func _parse_contents(d: Dictionary) -> Array[MailContent]:
	var contents: Array[MailContent] = []
	var rows := JsonReader.get_array(d, "content_list")
	for row in rows:
		if not (row is Dictionary):
			continue
		var amount := MailboxValueReader.int_of(row.get("amount", null))
		# 数量 0 の添付は付与の対象にならない（サーバーも受け取りで除く）ので、一覧にも出さない
		if amount == 0:
			continue
		contents.append(
			MailContent.new(
				MailboxValueReader.string_of(row.get("content_type", null)),
				MailboxValueReader.string_of(row.get("content_mst_id", null)),
				amount,
				MailboxValueReader.string_of(row.get("content_type_label", null)),
				MailboxValueReader.string_of(row.get("rarity", null)),
				MailboxValueReader.bool_of(row.get("is_highlight", null))
			)
		)
	return contents


## unread_counts → カテゴリ名 → int。配列（D6 の空）は警告を出さず空の辞書にする。
static func _parse_unread_counts(data: Dictionary) -> Dictionary:
	var raw: Variant = data.get("unread_counts", null)
	var counts := {}
	if not (raw is Dictionary):
		return counts
	for category: Variant in raw:
		counts[str(category)] = MailboxValueReader.int_of(raw[category])
	return counts

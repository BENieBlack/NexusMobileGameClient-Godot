## 録画ドライバー（debug/e2e_mailbox_driver.gd）用の、メール一覧の出力。
##
## 目的: mailbox_presenter.gd から、一覧を名前（mst_mailbox_id の rec_mail_ の後ろ）で引く・要約する静的関数を切り出した。
##       状態を持たない。呼び出し口（displayed_mail_names・mail_of・row_of・summary_line）は presenter が委譲で残す。
class_name MailboxRecording
extends RefCounted

const NAME_PREFIX := "rec_mail_"


## 表示順の名前（rec_mail_ の後ろ）。
static func displayed_mail_names(mail_list: MailList) -> Array[String]:
	var names: Array[String] = []
	for mail in mail_list.mails:
		names.append(mail.mst_mailbox_id.trim_prefix(NAME_PREFIX))
	return names


## 名前（rec_mail_ の後ろ）のメール。無ければ null。
static func mail_of(mail_list: MailList, mail_name: String) -> MailItem:
	for mail in mail_list.mails:
		if mail.mst_mailbox_id.trim_prefix(NAME_PREFIX) == mail_name:
			return mail
	return null


## 未読数の出力（「カテゴリ:数,...」。0 のカテゴリは出さない）と合計・件数。
static func summary_line(mail_list: MailList) -> String:
	var counts: Array[String] = []
	for category in MailFilter.CATEGORIES:
		var count := mail_list.unread_count_of(category)
		if count > 0:
			counts.append("%s:%d" % [category, count])
	return (
		"mailbox rows=%d total_unread=%d order=%s unread_counts=%s"
		% [
			mail_list.mails.size(),
			mail_list.total_unread,
			",".join(displayed_mail_names(mail_list)),
			",".join(counts),
		]
	)

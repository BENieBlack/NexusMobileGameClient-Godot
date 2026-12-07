## MailboxRecording（録画ドライバー用の、一覧の名前引き・要約）の単体テスト。
extends GdUnitTestSuite


func _mail(id: int, mst_id: String) -> MailItem:
	var mail := MailItem.new()
	mail.trx_mailbox_id = id
	mail.mst_mailbox_id = mst_id
	return mail


func _list() -> MailList:
	var mails: Array[MailItem] = [_mail(1, "rec_mail_a"), _mail(2, "rec_mail_b")]
	return MailList.new(mails, {"system": 2, "reward": 0}, 2)


## 前提: rec_mail_ 付きのメールが 2 件。期待: 表示順に、接頭辞を除いた名前が返り、名前でメールを引ける。無い名前は null。
func test_names_and_lookup() -> void:
	var list := _list()
	assert_array(MailboxRecording.displayed_mail_names(list)).is_equal(["a", "b"])
	assert_int(MailboxRecording.mail_of(list, "b").trx_mailbox_id).is_equal(2)
	assert_object(MailboxRecording.mail_of(list, "zzz")).is_null()


## 前提: system の未読が 2、reward は 0。期待: 0 のカテゴリを出さず、件数・合計・順序を 1 行にする。
func test_summary_line() -> void:
	assert_str(MailboxRecording.summary_line(_list())).is_equal(
		"mailbox rows=2 total_unread=2 order=a,b unread_counts=system:2"
	)

## MailItem.is_receivable など、表示の可否の規則の単体テスト（client_design.md 3-2・5-7・8-1）。
extends GdUnitTestSuite


func _gold() -> Array[MailContent]:
	return [MailContent.new("gold", "gold", 100)]


func _mail(contents: Array[MailContent], received: bool = false, expired: bool = false) -> MailItem:
	var mail := MailItem.new()
	mail.contents = contents
	mail.is_received = received
	mail.is_expired = expired
	return mail


## 前提: 添付あり・未受け取り・期限内。期待: 受け取れる。
func test_receivable() -> void:
	assert_bool(_mail(_gold()).is_receivable()).is_true()


## 前提: 添付なし・受け取り済み・期限切れ。期待: どれも受け取れない。
func test_not_receivable() -> void:
	assert_bool(_mail([]).is_receivable()).is_false()
	assert_bool(_mail(_gold(), true).is_receivable()).is_false()
	assert_bool(_mail(_gold(), false, true).is_receivable()).is_false()


## 前提: custom を含む（他の添付と混ざっていても）。期待: 受け取れない（MB-U1・5-7）。
func test_custom_is_not_receivable() -> void:
	var contents: Array[MailContent] = [
		MailContent.new("gold", "gold", 1), MailContent.new("custom", "x", 1)
	]
	var mail := _mail(contents)
	assert_bool(mail.has_unreceivable_content()).is_true()
	assert_bool(mail.is_receivable()).is_false()
	assert_bool(_mail(_gold()).has_unreceivable_content()).is_false()

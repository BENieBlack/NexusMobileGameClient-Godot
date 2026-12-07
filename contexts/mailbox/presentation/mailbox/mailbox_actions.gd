## メール画面の書き込み操作（open・receive・lock・receive_all）の呼び出し係。
##
## 目的: mailbox_presenter.gd から、UseCase の呼び出しと冪等キーの扱い・録画用の記録（last_action）を切り出した。
##       画面を離れたあとに応答が返っても、冪等キーの後始末と last_action の記録は行う（画面は触らない）。
##       画面の状態（_busy・_dirty・重ねる部品）は触らない。呼び出して結果を返すだけで、反映は presenter が決める。
## 冪等キー（client_design.md 4-2）: 操作ごとのスロット名で持つ（open・receive はメールごと、lock はメールと値ごと、
##   receive_all はカテゴリごと）。成功したら捨て、失敗したら IdempotencyKey.can_reuse(error.kind) が偽（BUSINESS）の
##   ときだけ作り直す（通信断・409・503・429・500 は同じキーで再送する）。list は付けない。キーの値は出力しない。
class_name MailboxActions
extends RefCounted

## 最後の書き込み操作の結果（録画ドライバーの出力用。{kind, ok, error_code, received}。まだ無ければ空）
var last_action: Dictionary = {}

var _open_mail: OpenMailUseCase
var _receive_mail: ReceiveMailUseCase
var _receive_all: ReceiveAllMailUseCase
var _lock_mail: LockMailUseCase
## 冪等キー（スロット名 → キー）。値は出力しない
var _keys: Dictionary = {}


func setup(
	open_mail: OpenMailUseCase,
	receive_mail: ReceiveMailUseCase,
	receive_all: ReceiveAllMailUseCase,
	lock_mail: LockMailUseCase
) -> void:
	_open_mail = open_mail
	_receive_mail = receive_mail
	_receive_all = receive_all
	_lock_mail = lock_mail


## 既読にする（詳細を開いた直後）。
func open(mail: MailItem) -> Result:
	var slot := "open:%d" % mail.trx_mailbox_id
	var result := await _open_mail.handle(mail.trx_mailbox_id, _key(slot))
	_settle_key(slot, result)
	last_action = _action("open", result)
	return result


## 受け取る（未読なら open → receive）。どちらの段で失敗したかで、捨てるキーを分ける。
func receive(mail: MailItem) -> ReceiveMailResult:
	var open_slot := "open:%d" % mail.trx_mailbox_id
	var receive_slot := "receive:%d" % mail.trx_mailbox_id
	var result := await _receive_mail.handle(mail, _key(open_slot), _key(receive_slot))
	last_action = _action("receive", result)
	if result.ok:
		last_action["received"] = _received_text(result.views)
		_keys.erase(open_slot)
		_keys.erase(receive_slot)
	elif result.failed_step == ReceiveMailResult.FailedStep.OPEN:
		_settle_key(open_slot, result)
	else:
		_settle_key(receive_slot, result)
	return result


## ロックの付け外し（value が新しい値）。
func lock(mail: MailItem, value: bool) -> Result:
	var slot := "lock:%d:%s" % [mail.trx_mailbox_id, str(value)]
	var result := await _lock_mail.handle(mail.trx_mailbox_id, value, _key(slot))
	_settle_key(slot, result)
	last_action = _action("lock", result)
	return result


## 一括受け取り。mails は添付の名前・絵の引き用（受け取り直前の一覧）。
func receive_all(category: String, mails: Array[MailItem]) -> ReceiveAllMailResult:
	var slot := "receive_all:%s" % category
	var result := await _receive_all.handle(category, _key(slot), mails)
	last_action = _action("receive_all", result)
	if result.ok:
		last_action["received"] = _received_text(result.views)
		_keys.erase(slot)
	else:
		_settle_key(slot, result)
	return result


## スロットのキーを返す（無ければ作る）。
func _key(slot: String) -> String:
	if not _keys.has(slot):
		_keys[slot] = IdempotencyKey.generate()
	return _keys[slot]


## 通信のあとのキーの扱い: 成功したら捨てる。失敗は can_reuse が偽（BUSINESS）のときだけ作り直す
## （通信断・409・503・429・500 は同じキーのまま、再送で二重処理にならない）。
func _settle_key(slot: String, result: Result) -> void:
	if result.ok or not IdempotencyKey.can_reuse(result.error.kind):
		_keys.erase(slot)


## 録画ドライバー用の記録（鍵・キーの値は入れない）。
func _action(kind: String, result: Result) -> Dictionary:
	return {
		"kind": kind,
		"ok": result.ok,
		"error_code": -1 if result.ok else result.error.error_code,
		"received": "",
	}


## 「type:id:amount,...」（受け取った添付。録画の出力用）。
func _received_text(views: Array[MailContentView]) -> String:
	var parts: Array[String] = []
	for view in views:
		parts.append("%s:%s:%d" % [view.type, view.id, view.amount])
	return ",".join(parts)

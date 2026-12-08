## メール UseCase のテスト用の偽物（Repository・mst_item）。呼び出しの順と引数を記録する。
class_name FakeMailboxRepositories
extends RefCounted


## 偽のメール API。結果を差し替えられ、呼び出しを calls に記録する（"open"・"receive" など。順序の確認用）。
class FakeMailbox:
	extends MailboxRepository
	var list_result: FetchMailListResult = FetchMailListResult.new()
	var open_result: Result = Result.success()
	var receive_result: ReceiveMailResult = ReceiveMailResult.new()
	var receive_all_result: ReceiveAllMailResult = ReceiveAllMailResult.new()
	var lock_result: Result = Result.success()
	var calls: Array[String] = []
	var filters: Array[MailFilter] = []
	## 渡された冪等キー（呼び出しごと。値は出力しない）
	var keys: Array[String] = []
	var categories: Array[String] = []
	var lock_values: Array[bool] = []

	func fetch_list(filter: MailFilter) -> FetchMailListResult:
		calls.append("list")
		filters.append(filter)
		return list_result

	func open(_id: int, key: String) -> Result:
		calls.append("open")
		keys.append(key)
		return open_result

	func receive(_id: int, key: String) -> ReceiveMailResult:
		calls.append("receive")
		keys.append(key)
		return receive_result

	func receive_all(category: String, key: String) -> ReceiveAllMailResult:
		calls.append("receive_all")
		categories.append(category)
		keys.append(key)
		return receive_all_result

	func lock(_id: int, is_locked: bool, key: String) -> Result:
		calls.append("lock")
		lock_values.append(is_locked)
		keys.append(key)
		return lock_result


## 応答を止められる偽の Repository（hold が真の間、応答を返さずに待つ。release で再開する）。
class GatedMailbox:
	extends FakeMailbox
	signal released
	var hold: bool = false

	func release() -> void:
		hold = false
		released.emit()

	func fetch_list(filter: MailFilter) -> FetchMailListResult:
		var result := super.fetch_list(filter)
		if hold:
			await released
		return result

	func open(id: int, key: String) -> Result:
		var result := super.open(id, key)
		if hold:
			await released
		return result

	func receive(id: int, key: String) -> ReceiveMailResult:
		var result := super.receive(id, key)
		if hold:
			await released
		return result

	func receive_all(category: String, key: String) -> ReceiveAllMailResult:
		var result := super.receive_all(category, key)
		if hold:
			await released
		return result

	func lock(id: int, is_locked: bool, key: String) -> Result:
		var result := super.lock(id, is_locked, key)
		if hold:
			await released
		return result


## 偽の MstItemRepository。names の ID だけ名前つき（types があれば type も）で返し、無ければ null。
class FakeItems:
	extends MstItemRepository
	var names: Dictionary = {}
	var types: Dictionary = {}
	var asked: Array[String] = []

	func get_by_id(id: String) -> MstItem:
		asked.append(id)
		if not names.has(id):
			return null
		var item := MstItem.new()
		item.id = id
		item.name = str(names[id])
		item.type = str(types.get(id, ""))
		return item


## 添付 1 件（テストの簡略化用）。
static func content(type: String, id: String, amount: int, label: String = "") -> MailContent:
	return MailContent.new(type, id, amount, label)


## メール 1 通（既定は未読・添付なし）。
static func mail(id: int, is_unread: bool = true, contents: Array[MailContent] = []) -> MailItem:
	var item := MailItem.new()
	item.trx_mailbox_id = id
	item.is_unread = is_unread
	item.contents = contents
	return item

## 失敗したリクエストの観測の保管（client_design 4-4）。ApiClient.failure_observer の受け皿。
##
## 観測した時点で RequestAllowlist にかけ、許可した項目だけを残す（秘密を含む生のヘッダー全体を
## メモリに溜めない）。直近 ReportLimits.OBSERVATION_KEEP 件を serial（ApiClient の連番。AppError.request_serial
## と同じ値）をキーに持ち、古いものから捨てる。
## 1 件の形（Dictionary）: {method: 大文字のメソッド, status: HTTP ステータス, selected: RequestAllowlist.select の結果}
class_name RequestObservations
extends RefCounted

var _items: Dictionary = {}
var _order: Array[int] = []


func record(
	method: String,
	endpoint: String,
	headers: PackedStringArray,
	body_string: String,
	http_status: int,
	serial: int
) -> void:
	_items[serial] = {
		"method": method.to_upper(),
		"status": http_status,
		"selected": RequestAllowlist.select(method, endpoint, headers, body_string),
	}
	_order.append(serial)
	while _order.size() > ReportLimits.OBSERVATION_KEEP:
		_items.erase(_order.pop_front())


## serial の観測を snapshot の request_* に写す。対応が無ければ何もしない（has_request は偽のまま）
func fill(snapshot: ReportSnapshot, serial: int) -> void:
	if serial == 0 or not _items.has(serial):
		return
	var observed: Dictionary = _items[serial]
	var selected: Dictionary = observed["selected"]
	snapshot.has_request = true
	snapshot.http_status = int(observed["status"])
	snapshot.request_registered = bool(selected["registered"])
	snapshot.request_method = String(observed["method"])
	snapshot.request_endpoint = String(selected["path"])
	snapshot.request_headers = selected["headers"]
	snapshot.request_query = selected["query"]
	snapshot.request_body = selected["body"]
	snapshot.operation = "%s %s" % [snapshot.request_method, snapshot.request_endpoint]

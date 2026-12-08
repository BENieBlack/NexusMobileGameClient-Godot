## ReverbClient が使う WebSocket の操作だけを持つ薄い包み（notification の data 層）。
##
## 目的: WebSocketPeer のメソッドは仮想ではなく、継承して差し替えても呼び出し側には届かない。
##       そのため、テストが偽の WebSocket を渡せるよう、ReverbClient が使う 7 つの操作だけをここに並べ、
##       既定は WebSocketPeer をそのまま呼ぶ。テストはこのクラスを継承して各メソッドを上書きする。
## 注意: 挙動は WebSocketPeer と同じ（引数・戻り値もそのまま）。ここに判断や状態を足さない。
##       製品のコードは差し替えない（ReverbClient.socket_factory は、テストが差し替える口）
class_name ReverbSocket
extends RefCounted

## 実体。偽物（継承したテスト用の物）が不要な WebSocketPeer を作らないよう、最初に使うときに作る
var _peer: WebSocketPeer = null


## 接続を始める。戻り値は WebSocketPeer.connect_to_url と同じ（OK なら成功）
func connect_to_url(url: String) -> int:
	return _get_peer().connect_to_url(url)


## 受信・状態を進める（毎フレーム呼ぶ）
func poll() -> void:
	_get_peer().poll()


## WebSocketPeer.STATE_CONNECTING / OPEN / CLOSING / CLOSED のどれか
func get_ready_state() -> int:
	return _get_peer().get_ready_state()


func get_available_packet_count() -> int:
	return _get_peer().get_available_packet_count()


func get_packet() -> PackedByteArray:
	return _get_peer().get_packet()


func send_text(message: String) -> int:
	return _get_peer().send_text(message)


func close() -> void:
	_get_peer().close()


func _get_peer() -> WebSocketPeer:
	if _peer == null:
		_peer = WebSocketPeer.new()
	return _peer

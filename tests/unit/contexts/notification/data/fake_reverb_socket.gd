## テスト用の偽の WebSocket（ReverbSocket の置き換え）。実ネットワークへは接続しない。
##
## 使い方: ReverbClient.socket_factory に、これを返す Callable を渡す。
##   state       get_ready_state が返す値（WebSocketPeer.STATE_*）。テストが書き換えて接続・切断を再現する
##   connect_result  connect_to_url が返す値（OK 以外で接続の失敗を再現する）
##   inbox       受信側に積むメッセージ（文字列）。get_packet が先頭から返す
##   sent        send_text で送られた文字列の記録
##   connected_urls  connect_to_url に渡された URL の記録
##   closed      close が呼ばれたか
class_name FakeReverbSocket
extends ReverbSocket

var state: int = WebSocketPeer.STATE_CONNECTING
var connect_result: int = OK
var inbox: Array[String] = []
var sent: Array[String] = []
var connected_urls: Array[String] = []
var closed: bool = false


func connect_to_url(url: String) -> int:
	connected_urls.append(url)
	return connect_result


func poll() -> void:
	pass


func get_ready_state() -> int:
	return state


func get_available_packet_count() -> int:
	return inbox.size()


## 本物は受信が空だと警告つきで空の配列を返す。偽物は警告なしで空の配列を返す（本物との差）
func get_packet() -> PackedByteArray:
	if inbox.is_empty():
		return PackedByteArray()
	return inbox.pop_front().to_utf8_buffer()


func send_text(message: String) -> int:
	sent.append(message)
	return OK


## 本物は CLOSING を経て CLOSED になる。偽物は即 CLOSED にする（本物との差。ReverbClient は
## close のあと _ws を捨てるので、経過の状態は見ない）
func close() -> void:
	closed = true
	state = WebSocketPeer.STATE_CLOSED

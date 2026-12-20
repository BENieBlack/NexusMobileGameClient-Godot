## Android の戻る操作（NOTIFICATION_WM_GO_BACK_REQUEST）を、誰かが処理したかを共有する状態。
##
## 目的: 戻る操作は、ダイアログ（QA の報告など）・重ねる部品・画面の presenter・ルーターに同時に届く。
##       先に処理したものが後続を止められるよう、処理した事実を 1 つの場所（ツリーの root の meta）に置く。
## 流れ（1 回の戻る操作ごと）:
##   1. ルーター（オートロード）が通知を受けたら begin() で開始し、判定を次の処理（call_deferred）に回す
##   2. ダイアログ・重ねる部品が処理したら consume() を呼ぶ（OverlayHost の handle_back_request）
##   3. presenter は通知の中で is_consumed() を見て、処理済みなら何もしない
##   4. ルーターの判定で end() を呼ぶ（処理済みだったかを返し、状態を戻す）
## 注意: begin() から end() の間だけ有効。戻る操作の外で consume() しても記録しない（テストなどへの影響を避ける）。
## 状態は静的な変数ではなく root の meta に持つ（依存の検査 V1 は可変の static var を禁じる）。
class_name BackRequest
extends RefCounted

const STATE_KEY := &"back_request_state"


## 1 回の戻る操作を開始する（ルーターの通知の中で呼ぶ）。
static func begin(node: Node) -> void:
	node.get_tree().root.set_meta(STATE_KEY, {"consumed": false})


## 戻る操作を処理した（開始されていなければ何もしない）。
static func consume(node: Node) -> void:
	var state: Dictionary = _state(node)
	if not state.is_empty():
		state["consumed"] = true


## 誰かが処理したか（開始されていなければ偽）。
static func is_consumed(node: Node) -> bool:
	var state: Dictionary = _state(node)
	return not state.is_empty() and state["consumed"]


## 判定の後に状態を戻す。処理済みだったかを返す。
static func end(node: Node) -> bool:
	var handled := is_consumed(node)
	node.get_tree().root.remove_meta(STATE_KEY)
	return handled


static func _state(node: Node) -> Dictionary:
	if node == null or not node.is_inside_tree():
		return {}
	return node.get_tree().root.get_meta(STATE_KEY, {})

## 画面ごとの e2e ドライバーが E2EDriver から借りる操作の束（デバッグ専用。debug/ なので製品の複製には入らない）。
##
## 目的: ログインボーナス・規約の閲覧の操作を E2EDriver から分けても、クリックの送り方・静止画・画面の時間の
##       リセットは E2EDriver のものを使う（状態を二重に持たない）。いずれも E2EDriver のメソッドを Callable で受けるだけ。
class_name E2eScreenOps
extends RefCounted

## ビューポート座標をクリックする。引数: (座標: Vector2, 進む操作に数えるか: bool)
var click_at: Callable
## ボタンが見えて押せるとき、画面に出てから待って中心をクリックする。引数: (ボタン: Button, 進む操作に数えるか: bool)
var click_if_ready: Callable
## クリック送信中かを返す。引数なし
var is_clicking: Callable
## 条件が揃えば静止画を 1 回撮る。引数: (キー: String, 待ち秒: float, ファイル名: String)
var shot: Callable
## 現在の画面に入ってからの秒数を 0 に戻す。引数なし
var reset_scene_time: Callable


func _init(
	p_click_at: Callable,
	p_click_if_ready: Callable,
	p_is_clicking: Callable,
	p_shot: Callable,
	p_reset_scene_time: Callable
) -> void:
	click_at = p_click_at
	click_if_ready = p_click_if_ready
	is_clicking = p_is_clicking
	shot = p_shot
	reset_scene_time = p_reset_scene_time

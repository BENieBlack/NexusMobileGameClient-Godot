## player のテスト用の入力の作り方（S5b）。login 応答の本文（辞書）から、型付きの PlayerSnapshot・PlayerState を作る。
## 変換は本番と同じ LoginResponse を通す（行の読み方を二重に持たない）。本文のキーは login 応答と同じ
## （sys_player・trx_item_list・trx_wallet_list・trx_stamina_list・trx_diamond）。
class_name PlayerFixtures
extends RefCounted


static func snapshot(
	body: Dictionary, offset: int = 0, has_server_time: bool = false
) -> PlayerSnapshot:
	var player := LoginResponse.from_dict(body).player
	player.server_time_offset_seconds = offset
	player.has_server_time = has_server_time
	return player


static func state(body: Dictionary, offset: int = 0, has_server_time: bool = false) -> PlayerState:
	var player := snapshot(body, offset, has_server_time)
	return PlayerState.new(
		player.sys_player,
		player.items,
		player.wallets,
		player.staminas,
		player.diamond,
		player.server_time_offset_seconds,
		player.has_server_time
	)

## login の結果のうち、プレイヤーと所持データを player の保持先に反映する UseCase（client_design.md 2-1・4 節）。
##
## 目的: 他コンテキスト（login）が player の中身（entities・Repository）を知らずに、公開 UseCase だけで
##       プレイヤー・所持データを渡せるようにする（architecture.md 2 節 他コンテキスト）。
## 入力: PlayerSnapshot（core/domain/models。応答の辞書は data 層の LoginResponse が変換済み。null と欠落の規則 D3 も済）。
##   sys_player・所持データ 3 種・有償ダイヤ・サーバー時刻のオフセットとその有効フラグを持つ。
## 失敗の扱い: 失敗しない（メモリに置くだけ）。他の UseCase と形をそろえて Result を返す。
class_name ApplyLoginDataUseCase
extends RefCounted

var _player_repository: PlayerRepository


func _init(player_repository: PlayerRepository) -> void:
	_player_repository = player_repository


func handle(snapshot: PlayerSnapshot) -> Result:
	_player_repository.replace(
		PlayerState.new(
			snapshot.sys_player,
			snapshot.items,
			snapshot.wallets,
			snapshot.staminas,
			snapshot.diamond,
			snapshot.server_time_offset_seconds,
			snapshot.has_server_time
		)
	)
	return Result.success()

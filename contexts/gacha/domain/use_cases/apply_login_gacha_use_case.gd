## login の応答の trx_gacha_list・daily_reset_at を、ガチャの保持へ置き換える UseCase（login が呼ぶ公開 UseCase。
## gacha client_design.md 3-1・5-2）。
##
## 目的: login の応答（TrxGacha の配列。core/domain/models。LoginResponse が TrxGacha.parse_list で作る）を受けて、
##       メモリへ置く。型は core にあるので login も gacha も参照できる（information と同じ向き）。
## 流れ（handle）: 保持を**全量**置き換える。キーが無かった応答（旧サーバー・空）も、前回の値を残さず空にする
##       （キーの有無で現状維持にするのは updated_resources だけ。5-2）。
## login が失敗したときは呼ばれない（LoginUseCase が成功したときだけ呼ぶ）。
class_name ApplyLoginGachaUseCase
extends RefCounted

var _repository: GachaStateRepository


func _init(repository: GachaStateRepository) -> void:
	_repository = repository


func handle(rows: Array[TrxGacha], daily_reset_at: String) -> void:
	_repository.replace_all(rows, daily_reset_at)

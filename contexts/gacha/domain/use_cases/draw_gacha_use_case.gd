## ガチャを 1 回分引く UseCase（POST /gacha/draw。gacha client_design.md 4-2）。
##
## 流れ（handle）:
##   1. GachaRepository.draw で送る。失敗ならその結果（AppError）をそのまま返す（所持・状態は触らない）
##   2. 成功したときだけ反映する:
##      (a) updated_resources を player の公開 UseCase（ApplyUpdatedResourcesUseCase）へ渡す
##          （キーがあれば上書き・無ければ現状維持）
##      (b) 応答の外側の trx_gacha で、保持の該当ガチャの行を置き換える（更新の正。保持に無ければ追加）。
##          trx_gacha が読めなかった（null）ときは状態を触らない
##   3. 景品が 0 件のときは、消費は済んでいるので反映したうえで、結果を出さず汎用の失敗（PARSE）にする
##      （draw_count と同数が契約なので通常は起きない。5-1）
##   4. 結果（DrawGachaResult。prizes・next_step）を返す
## 冪等キー: 持つのは呼び出し元（presenter）。draw のたびに IdempotencyKey.generate()、通信断・409・503 の再送は
##   同じキー、BUSINESS の後は新しいキー（IdempotencyKey.can_reuse）。成功したら捨てる。
## 失敗の扱い: 例外にせず、結果の ok・error で返す。error_code の分類は GachaError。
class_name DrawGachaUseCase
extends RefCounted

var _gacha_repository: GachaRepository
var _state_repository: GachaStateRepository
var _apply_updated_resources: ApplyUpdatedResourcesUseCase


func _init(
	gacha_repository: GachaRepository,
	state_repository: GachaStateRepository,
	apply_updated_resources: ApplyUpdatedResourcesUseCase
) -> void:
	_gacha_repository = gacha_repository
	_state_repository = state_repository
	_apply_updated_resources = apply_updated_resources


func handle(
	mst_gacha_id: String, draw_count: int, selected_candidate_id: String, idempotency_key: String
) -> DrawGachaResult:
	# --- 1. 送信 ---
	var result := await _gacha_repository.draw(
		mst_gacha_id, draw_count, selected_candidate_id, idempotency_key
	)
	if not result.ok:
		return result

	# --- 2. 反映（成功したときだけ）---
	_apply_updated_resources.handle(result.updated_resources)
	if result.trx_gacha != null:
		_state_repository.upsert(result.trx_gacha)

	# --- 3. 景品が無い応答は、結果を出さず汎用の失敗にする ---
	if result.prizes.is_empty():
		var failed := DrawGachaResult.new(AppError.new(AppError.Kind.PARSE, "empty prize_list"))
		failed.applied = true
		return failed
	return result

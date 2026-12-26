## ガチャの API 呼び出しの契約（architecture.md 7 節）。
##
## 目的: DrawGachaUseCase が通信の実装を知らずに、テストでは偽物に差し替えられるようにする。
## 実装: contexts/gacha/data/repositories/gacha_api_repository.gd。
## 失敗は例外にせず、結果の error（AppError）で返す。
class_name GachaRepository
extends RefCounted


## POST /gacha/draw。idempotency_key は必ず付ける（空にしない。draw のたびに新しく振る。G-F8）。
## selected_candidate_id が空のときは、本文にキーごと入れない。
## 同じキーで再送してよいのは応答が届かなかったとき（通信断・409・503 など）だけ。
## 業務エラー（BUSINESS）の後は新しいキー（IdempotencyKey.can_reuse）。
func draw(
	_mst_gacha_id: String,
	_draw_count: int,
	_selected_candidate_id: String,
	_idempotency_key: String
) -> DrawGachaResult:
	push_error("未実装: GachaRepository.draw")
	return null

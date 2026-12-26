## 一覧の表示値（GachaSummary の配列）を作る UseCase（gacha client_design.md 4-6）。通信しない。
##
## 一覧に出すガチャ: 保持している trx_gacha_list に含まれ（is_delete が真の行は除く）、かつ MstGachaRepository に行があり
##   is_active が真のもの。**端末の時刻で start_at・end_at を比べて除外しない**（Clock も使わない。期間外は draw の 19003 で気づく）。
##   trx_gacha_list に無いガチャ（マスターに行があっても）・マスターに行が無いガチャは出さない。
## 並び: MstGachaRepository.get_all の順（sort_desc 降順・id 昇順）。サーバーの trx_gacha_list の並びには依存しない。
## 読めない・0 件のときは空の配列（画面が「開催中のガチャはありません」などを出す）。
class_name GetGachaListUseCase
extends RefCounted

var _state_repository: GachaStateRepository
var _mst_gacha_repository: MstGachaRepository


func _init(
	state_repository: GachaStateRepository, mst_gacha_repository: MstGachaRepository
) -> void:
	_state_repository = state_repository
	_mst_gacha_repository = mst_gacha_repository


func handle() -> Array[GachaSummary]:
	var summaries: Array[GachaSummary] = []
	for master in _mst_gacha_repository.get_all():
		if not master.is_active:
			continue
		var row := _state_repository.find(master.id)
		if row == null or row.is_delete:
			continue
		var summary := GachaSummary.new()
		summary.mst_gacha_id = master.id
		summary.title = master.title
		summary.has_step_up = master.has_step_up
		summary.current_step = row.current_step
		summary.daily_limit = master.daily_limit
		summary.daily_draw_count = row.daily_draw_count
		summaries.append(summary)
	return summaries

## GachaRepository.draw() と DrawGachaUseCase.handle() の結果（POST /gacha/draw）。
##
## 項目（成功のとき）:
##   prizes             引いた景品。prize_list の順のまま（G-F7）
##   next_step          次のステップ。has_next_step が偽、または next_step_info が無い・読めないときは null
##   trx_gacha          応答の外側の trx_gacha（更新の正。daily_reset_at つき）。キー無し・null・辞書でないときは null
##                      （null のときは保持を更新しない）
##   updated_resources  応答の updated_resources（ApplyUpdatedResourcesUseCase への入力）。無ければ何も持たない値
## 失敗は error（AppError）。BUSINESS の分類は GachaError が error_code で行う。
## 契約ごとの専用型（共用しない方針）。応答の型（DrawGachaResponse。data）は domain に出さない。
class_name DrawGachaResult
extends Result

var prizes: Array[GachaPrize] = []
var next_step: GachaNextStep = null
var trx_gacha: TrxGacha = null
var updated_resources: UpdatedResources = UpdatedResources.new()
## 失敗のうち、消費と保持の反映が済んでいるもの（景品 0 件）。引き直すと二重に消費されるため、画面は引けない状態にする
var applied: bool = false


func _init(
	p_error: AppError = null,
	p_prizes: Array[GachaPrize] = [],
	p_next_step: GachaNextStep = null,
	p_trx_gacha: TrxGacha = null,
	p_updated_resources: UpdatedResources = null
) -> void:
	super(p_error == null, p_error)
	prizes = p_prizes
	next_step = p_next_step
	trx_gacha = p_trx_gacha
	if p_updated_resources != null:
		updated_resources = p_updated_resources

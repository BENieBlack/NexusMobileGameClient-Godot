## ガチャ API の呼び出し（GachaRepository の実装）。
##
## 流れ（draw）:
##   1. POST /gacha/draw を、冪等キーつきで送る。本文は mst_gacha_id・draw_count、候補を選んだときだけ
##      selected_candidate_id（無いときはキーごと送らない）。認証は ApiClient が付け、401 は refresh して 1 回だけ再送する
##   2. 失敗は ApiResult.to_app_error() で返す
##   3. 成功は DrawGachaResponse.from_dict(...).to_domain()
## 冪等キー: draw のたびに新しく振る（G-F8）。通信断・409・503 の再送だけ同じキー、業務エラー（299）の後は
##   新しいキー（IdempotencyKey.can_reuse。キーの持ち主は呼び出し元の presenter）。
class_name GachaApiRepository
extends GachaRepository

var _api_client: ApiClient


func _init(api_client: ApiClient) -> void:
	_api_client = api_client


func draw(
	mst_gacha_id: String, draw_count: int, selected_candidate_id: String, idempotency_key: String
) -> DrawGachaResult:
	var body := {"mst_gacha_id": mst_gacha_id, "draw_count": draw_count}
	# 候補の選択が無いときは、キーごと送らない（null も送らない）
	if selected_candidate_id != "":
		body["selected_candidate_id"] = selected_candidate_id
	var api_result := await _api_client.request(
		"POST", "/gacha/draw", body, {"idempotency_key": idempotency_key}
	)
	if not api_result.ok:
		return DrawGachaResult.new(api_result.to_app_error())
	return DrawGachaResponse.from_dict(api_result.data).to_domain()

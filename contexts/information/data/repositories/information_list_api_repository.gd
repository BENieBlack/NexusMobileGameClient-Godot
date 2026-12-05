## お知らせ一覧の取得（InformationListRepository の実装。client_design.md 4-1）。
##
## 流れ: POST /information/list。本文は {}（絞り込み・ページングは送らない）。認証必須
##       （Authorization・401 の refresh は ApiClient が行う）。
## 冪等キーは付けない（options を渡さない）: 付けると 2xx の応答が 24 時間保存され、
##       同じキーの再送に古い一覧が返るため。ApiClient は options.idempotency_key があるときだけヘッダーを付ける。
## 失敗は ApiResult.to_app_error() で返す。
class_name InformationListApiRepository
extends InformationListRepository

var _api_client: ApiClient


func _init(api_client: ApiClient) -> void:
	_api_client = api_client


func fetch_list() -> FetchInformationListResult:
	var api_result := await _api_client.request("POST", "/information/list", {})
	if not api_result.ok:
		return FetchInformationListResult.new(api_result.to_app_error())
	return FetchInformationListResult.new(
		null, InformationListResponse.from_dict(api_result.data).to_domain()
	)

## お知らせ一覧の取得の契約（POST /information/list。architecture.md 7 節）。
##
## 実装: contexts/information/data/repositories/information_list_api_repository.gd。
## 冪等キーは付けない（付けると 2xx の応答が 24 時間保存され、古い一覧が返るため）。
## 失敗は例外にせず、結果の error（AppError）で返す。
class_name InformationListRepository
extends RefCounted


func fetch_list() -> FetchInformationListResult:
	push_error("未実装: InformationListRepository.fetch_list")
	return null
